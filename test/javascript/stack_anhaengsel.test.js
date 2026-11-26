// #2512: Anhängsel-Regel (Antwort-Card hängt an ihrer Aufgabe).
// Läuft ohne DOM: `node --test test/javascript/`.
import { test } from "node:test"
import assert from "node:assert/strict"
import { anhaengsel, mitAnhaengseln, bloecke, blockEnde } from "../../app/javascript/lib/stack_anhaengsel.js"

const card = (uuid, haengtAn) => ({ dataset: haengtAn ? { uuid, haengtAn } : { uuid } })
const namen = (liste) => liste.map(c => c.dataset.uuid)

const L = card("list:tasks"), T = card("task:1"), R = card("antwort:task-1", "task:1"), B = card("task:2")

test("Anhängsel einer Card", () => {
  assert.deepEqual(namen(anhaengsel([L, T, R, B], T)), ["antwort:task-1"])
  assert.deepEqual(anhaengsel([L, T, R, B], B), [])
})

test("Schließen nimmt die Anhängsel mit, in Stapel-Reihenfolge", () => {
  assert.deepEqual(namen(mitAnhaengseln([T], [L, T, R, B])), ["task:1", "antwort:task-1"])
  assert.deepEqual(namen(mitAnhaengseln([R], [L, T, R, B])), ["antwort:task-1"], "das Anhängsel allein nimmt den Wirt nicht mit")
})

test("Blöcke: Anhängsel gehört zum Wirt, auch wenn es woanders steht", () => {
  assert.deepEqual(bloecke([L, T, R, B]).map(namen), [["list:tasks"], ["task:1", "antwort:task-1"], ["task:2"]])
  assert.deepEqual(namen(bloecke([R, L, B, T]).flat()), ["list:tasks", "task:2", "task:1", "antwort:task-1"])
})

test("ohne Wirt im Stapel ist das Anhängsel eine gewöhnliche Card", () => {
  assert.deepEqual(bloecke([L, R, B]).map(namen), [["list:tasks"], ["antwort:task-1"], ["task:2"]])
})

test("Blockende: dahinter öffnet sich, was rechts neben dem Wirt aufgeht", () => {
  assert.equal(blockEnde(T, [L, T, R, B]), R)
  assert.equal(blockEnde(B, [L, T, R, B]), B)
})

test("Verschieben (Strg+Umschalt+Pfeil) tauscht ganze Blöcke", () => {
  // So rechnet _moveActiveCardPosition: Block der aktiven Card gegen den Nachbarblock.
  const bl = bloecke([L, T, R, B])
  ;[bl[1], bl[2]] = [bl[2], bl[1]]
  assert.deepEqual(namen(bl.flat()), ["list:tasks", "task:2", "task:1", "antwort:task-1"])
})
