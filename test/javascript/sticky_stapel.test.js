// #2325 (Hans): Sticky-Stapel — jede klebende Zeile klebt unter genau den
// Zeilen, deren Bereich sie umfasst; Freiraum am Ende schrumpft beim
// Hochscrollen. Reine Rechnung.
import { test } from "node:test"
import assert from "node:assert/strict"
import { stapelOben, luftNachScroll, stapelWaehlen } from "../../app/javascript/lib/sticky_stapel.js"

// Titel (umfasst alles), Antworten-Kopf (umfasst die Antworten), Stapel-
// Zeile, Kopf Antwort A, Nebenfaden-Kopf in A, Kopf Antwort B.
const zeilen = [
  { h: 70, bereich: [1, 2, 3, 4, 5] }, // zweizeiliger Titel
  { h: 39, bereich: [2, 3, 4, 5] },
  { h: 30, bereich: [3, 4, 5] },
  { h: 24, bereich: [4] },             // A umfasst nur ihren Nebenfaden
  { h: 22, bereich: [] },
  { h: 24, bereich: [] }
]
const hoehe = i => zeilen[i].h
const umfasst = (i, j) => zeilen[i].bereich.includes(j)

test("Höhen addieren sich lückenlos, ab der echten Titelhöhe", () => {
  assert.deepEqual(stapelOben(6, hoehe, umfasst, -16), [-16, 54, 93, 123, 147, 123])
})

test("der Kopf einer Antwort zählt nicht für die nächste Antwort", () => {
  const oben = stapelOben(6, hoehe, umfasst, 0)
  assert.equal(oben[5], oben[3], "B klebt, wo A klebte")
})

test("verborgene Zeilen (Höhe 0) nehmen keinen Platz", () => {
  const ohneStapel = i => (i === 2 ? 0 : zeilen[i].h)
  assert.deepEqual(stapelOben(6, ohneStapel, umfasst, 0), [0, 70, 109, 109, 133, 109])
})

test("Freiraum: bleibt, solange er im Blick gebraucht wird; schrumpft beim Hochscrollen", () => {
  // Inhalt 1000 + 300 Luft, Fenster 400, ganz unten: alle 300 im Blick.
  assert.equal(luftNachScroll({ scrollTop: 900, clientHeight: 400, scrollHeight: 1300, luft: 300 }), 300)
  // 100 hoch: nur noch 200 gebraucht.
  assert.equal(luftNachScroll({ scrollTop: 800, clientHeight: 400, scrollHeight: 1300, luft: 300 }), 200)
  // weit oben: weg.
  assert.equal(luftNachScroll({ scrollTop: 100, clientHeight: 400, scrollHeight: 1300, luft: 300 }), 0)
  assert.equal(luftNachScroll({ scrollTop: 0, clientHeight: 400, scrollHeight: 1000, luft: 0 }), 0)
})

// R2: Faden im Faden im Faden. Titel, Antworten-Zeile, Stapel-Zeile (Ebene -1),
// dann je Ebene Antwort-Kopf (48) und Faden-Kopf (30), innen eine Antwort der
// Ebene 2. Jede Zeile umfasst alles, was danach kommt (eine Kette).
const kette = [
  { ebene: -1, hoehe: 60 }, { ebene: -1, hoehe: 30 }, { ebene: -1, hoehe: 30 },
  { ebene: 0, hoehe: 48 }, { ebene: 0, hoehe: 30 },
  { ebene: 1, hoehe: 48 }, { ebene: 1, hoehe: 30 },
  { ebene: 2, hoehe: 48 }
]
const alles = (i, j) => i < j
const mit = (natuerlich) => kette.map((z, i) => ({ ...z, natuerlich: i === 7 ? natuerlich : -1000, ende: 5000 }))

test("R2: solange die innerste Antwort nicht klebt, kleben alle Ebenen", () => {
  const r = stapelWaehlen(mit(800), alles)
  assert.equal(r.tiefe, 0)
  assert.deepEqual(r.drin, kette.map(() => true))
  assert.equal(r.oben[7], 276)
})

test("R2: knapp unter der Klebe-Kante der kleinen Anordnung bleibt alles", () => {
  // Ohne Ebene 0 klebte sie bei 60+30+30+48+30 = 198.
  assert.equal(stapelWaehlen(mit(200), alles).tiefe, 0)
})

test("R2: klebt sie in der kleinen Anordnung, fällt Ebene 0 aus dem Stapel", () => {
  const r = stapelWaehlen(mit(198), alles)
  assert.equal(r.tiefe, 2)
  assert.deepEqual(r.drin, [true, true, true, false, false, true, true, true])
  assert.equal(r.oben[5], 120, "Ebene 1 rückt direkt unter die Antworten-Zeilen")
  assert.equal(r.oben[7], 198)
  assert.equal(r.oben[3], null)
})

test("R2: ist ihr Bereich zu Ende, zählt die Ebene nicht mehr", () => {
  const z = mit(-500).map((x, i) => (i === 7 ? { ...x, ende: 100 } : x))
  assert.equal(stapelWaehlen(z, alles).tiefe, 0)
})
