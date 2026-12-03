// #2153 (Hans): Die eingeklappte Gruppe soll nachrücken — klappt man die
// oberste eingeklappte Antwort auf, kommt die nächstältere als Vorschau
// hervor. Geprüft wird die reine Rechnung, ohne DOM.
import { test } from "node:test"
import assert from "node:assert/strict"
import { sichtbarkeit, nachGeruecktZahl, gelesen, stufe, naechsterOffen, DREHUNG } from "../../app/javascript/lib/antworten_nachruecken.js"

test("ohne Nachruecken ist jede aeltere Antwort versteckt", () => {
  const s = sichtbarkeit(5, 0)
  assert.deepEqual(s.versteckt, [true, true, true, true, true])
  assert.equal(s.kopfZahl, 5)
  assert.equal(s.kopfSichtbar, true)
})

// Gezaehlt wird vom JUENGSTEN Ende: die zuletzt geschriebene der aelteren
// kommt zuerst hervor, nicht die aelteste.
test("herausgeholt wird von hinten, nicht von vorn", () => {
  assert.deepEqual(sichtbarkeit(5, 1).versteckt, [true, true, true, true, false])
  assert.deepEqual(sichtbarkeit(5, 2).versteckt, [true, true, true, false, false])
})

// #2153 R2: Die Kopfzeile BLEIBT, wenn alle heraus sind — sonst gibt es keinen
// Weg zurueck. Nur der Zaehler („alle zeigen") verschwindet, das Einklappen
// kommt dafuer.
test("sind alle heraus, bleibt die Kopfzeile zum Einklappen", () => {
  const s = sichtbarkeit(3, 3)
  assert.deepEqual(s.versteckt, [false, false, false])
  assert.equal(s.kopfZahl, 0)
  assert.equal(s.kopfSichtbar, true)
  assert.equal(s.zaehlerSichtbar, false)
  assert.equal(s.einklappenSichtbar, true)
})

test("am Anfang gibt es nur den Zaehler, kein Einklappen", () => {
  const s = sichtbarkeit(5, 0)
  assert.equal(s.kopfSichtbar, true)
  assert.equal(s.zaehlerSichtbar, true)
  assert.equal(s.einklappenSichtbar, false)
})

test("mitten drin gibt es beides", () => {
  const s = sichtbarkeit(5, 2)
  assert.equal(s.zaehlerSichtbar, true)
  assert.equal(s.einklappenSichtbar, true)
  assert.equal(s.kopfZahl, 3)
})

// Ohne aeltere Antworten hat die Kopfzeile nichts zu tun.
test("ohne aeltere Antworten keine Kopfzeile", () => {
  const s = sichtbarkeit(0, 0)
  assert.equal(s.kopfSichtbar, false)
  assert.equal(s.zaehlerSichtbar, false)
  assert.equal(s.einklappenSichtbar, false)
})

test("die Kopfzahl zaehlt herunter", () => {
  assert.equal(sichtbarkeit(8, 0).kopfZahl, 8)
  assert.equal(sichtbarkeit(8, 3).kopfZahl, 5)
})

// --- das Nachruecken selbst ---

test("aufklappen der aeltesten sichtbaren holt eine weitere hervor", () => {
  assert.equal(nachGeruecktZahl(5, 0, { aeltesteSichtbar: true, jetztOffen: true }), 1)
  assert.equal(nachGeruecktZahl(5, 1, { aeltesteSichtbar: true, jetztOffen: true }), 2)
})

// Sonst rueckte bei jedem Klick irgendwo im Verlauf etwas nach.
test("eine Antwort weiter unten aufklappen holt nichts hervor", () => {
  assert.equal(nachGeruecktZahl(5, 2, { aeltesteSichtbar: false, jetztOffen: true }), 2)
})

// Einmal Herausgeholtes bleibt stehen — sonst springt die Liste unter dem
// Finger weg, wenn man dieselbe Antwort zweimal klickt.
test("zuklappen nimmt nichts zurueck", () => {
  assert.equal(nachGeruecktZahl(5, 2, { aeltesteSichtbar: true, jetztOffen: false }), 2)
})

test("ueber den Bestand hinaus geht es nicht", () => {
  assert.equal(nachGeruecktZahl(2, 2, { aeltesteSichtbar: true, jetztOffen: true }), 2)
})

// --- gemerkter Stand ---

test("ein gemerkter Stand wird gelesen, Unsinn faellt auf die Vorgabe", () => {
  assert.equal(gelesen("3", 8), 3)
  assert.equal(gelesen(null, 8), 0)
  assert.equal(gelesen("", 8), 0)
  assert.equal(gelesen("abc", 8), 0)
  assert.equal(gelesen("-2", 8), 0)
})

// Der Verlauf kann kuerzer geworden sein (Antwort geloescht) — dann darf ein
// alter, zu grosser Stand nicht mehr Karten zeigen, als es gibt.
test("ein zu grosser gemerkter Stand wird auf den Bestand gekappt", () => {
  assert.equal(gelesen("99", 4), 4)
  assert.equal(gelesen("5", 0), 0)
})

// --- #2699: das Chevron schaltet durch ---

test("#2699: die Stufe folgt dem Stand", () => {
  assert.equal(stufe(5, 0), "zu")
  assert.equal(stufe(5, 2), "halb")
  assert.equal(stufe(5, 5), "alle")
  assert.equal(stufe(5, 9), "alle", "ein zu grosser Stand ist alle")
})

test("#2699: Klick schaltet zu → alle → zu, halb → alle", () => {
  assert.equal(naechsterOffen(5, 0), 5)
  assert.equal(naechsterOffen(5, 5), 0)
  assert.equal(naechsterOffen(5, 2), 5)
})

test("#2699: Drehung wie im Bereich Details (0°, 45°, 90°)", () => {
  assert.deepEqual(DREHUNG, { zu: "", halb: "rotate(45deg)", alle: "rotate(90deg)" })
})
