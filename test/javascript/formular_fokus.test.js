// #2845 (aus immoOS #2359): Wohin geht der Cursor beim Aufklappen eines Formulars?
import { test } from "node:test"
import assert from "node:assert/strict"
import { fokusZiel } from "../../app/javascript/lib/formular_fokus.js"

// Feld-Attrappe: `picker` = data-controller des umgebenden Pickers (oder nil).
function feld(name, { picker = null, zuerst = false } = {}) {
  return {
    name,
    hasAttribute: (a) => a === "data-fokus-zuerst" && zuerst,
    closest: () => (picker ? { getAttribute: () => picker } : null),
  }
}

test("Personenfeld zuerst: still fokussiert", () => {
  const z = fokusZiel([feld("owner", { picker: "person-picker" }), feld("beginn")])
  assert.equal(z.feld.name, "owner")
  assert.equal(z.still, true)
})

test("normales Feld zuerst: normal fokussiert", () => {
  const z = fokusZiel([feld("label"), feld("owner", { picker: "person-picker" })])
  assert.deepEqual([z.feld.name, z.still], ["label", false])
})

test("Picker, der beim Fokus sucht, wird übersprungen", () => {
  const z = fokusZiel([feld("vorlage", { picker: "task-template-picker" }), feld("titel")])
  assert.deepEqual([z.feld.name, z.still], ["titel", false])
})

test("mehrere Controller am Picker: einer still-fähig genügt", () => {
  const z = fokusZiel([feld("wer", { picker: "entity-picker hilfe-zeiger" })])
  assert.equal(z.still, true)
})

test("data-fokus-zuerst gewinnt", () => {
  const z = fokusZiel([feld("a"), feld("b", { zuerst: true })])
  assert.equal(z.feld.name, "b")
})

test("keine Felder: kein Ziel", () => {
  assert.equal(fokusZiel([]), null)
})

// #2845: Im Kern trägt der Detailbereich der Aufgabe `task-pickers-summary` —
// das ist kein Picker, die Felder darunter sind normale Felder.
test("Controller mit „picker“ im Namen, aber kein Picker: normales Feld", () => {
  const z = fokusZiel([feld("text", { picker: "tri-disclosure task-pickers-summary" })])
  assert.deepEqual([z.feld.name, z.still], ["text", false])
})

test("Picker außerhalb des Formulars zählt nicht", () => {
  const aussen = { getAttribute: () => "person-picker" }
  const f = { name: "text", hasAttribute: () => false, closest: () => aussen }
  const z = fokusZiel([f], { contains: (el) => el !== aussen })
  assert.deepEqual([z.feld.name, z.still], ["text", false])
})
