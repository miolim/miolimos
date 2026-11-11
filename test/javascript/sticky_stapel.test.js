// #2325 (Hans): Sticky-Stapel — jede klebende Zeile klebt unter genau den
// Zeilen, deren Bereich sie umfasst; Freiraum am Ende schrumpft beim
// Hochscrollen. Reine Rechnung.
import { test } from "node:test"
import assert from "node:assert/strict"
import { stapelOben, luftNachScroll } from "../../app/javascript/lib/sticky_stapel.js"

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
