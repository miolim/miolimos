// #1642: Ein Modifier statt drei Kombinationen. Geprüft wird die Entscheidung
// ohne DOM: `node --test test/javascript/`.
import { test } from "node:test"
import assert from "node:assert/strict"
import { grundart, ohneModifier, OEFFNUNGSARTEN } from "../../app/javascript/lib/blade_open_menu.js"

test("schlichter Klick ersetzt", () => {
  assert.equal(grundart({}), "ersetzen")
  assert.equal(grundart(undefined), "ersetzen")
})

test("Umschalt fragt per Menue", () => {
  assert.equal(grundart({ shiftKey: true }), "menue")
})

test("Alt ist kein Modifier mehr (#1509 abgeloest)", () => {
  assert.equal(grundart({ altKey: true }), "ersetzen")
  assert.equal(grundart({ altKey: true, shiftKey: true }), "menue",
               "Umschalt sticht — Alt spielt keine Rolle mehr")
})

test("Cmd/Strg gehoert dem Browser", () => {
  assert.equal(grundart({ metaKey: true }), "browser")
  assert.equal(grundart({ ctrlKey: true }), "browser")
  assert.equal(grundart({ ctrlKey: true, shiftKey: true }), "browser",
               "auch mit Umschalt: erst der Browser")
})

test("das Menue bietet genau die fuenf Oeffnungsarten (#2367: neu ganz unten)", () => {
  assert.deepEqual(OEFFNUNGSARTEN, ["ende", "rechts", "links", "ersetzen", "neu"])
})

// #2054 (Hans): „Im Moment lassen sich mehrere Cards nicht mobil im Stack
// öffnen, weil der Stack immer ersetzt wird." Auf dem Handy gibt es keine
// Modifier — jeder Tipp war „ersetzen", und die vorige Karte verschwand
// stillschweigend.
test("auf dem Handy haengt der schlichte Tipp an, statt zu ersetzen", () => {
  assert.equal(grundart({}, { mobil: true }), "rechts")
  assert.equal(grundart(undefined, { mobil: true }), "rechts")
})

// Die Modifier bleiben, wo es sie gibt (Tablet mit Tastatur, Maus am Handy):
// Das Handy aendert nur, was der SCHLICHTE Klick bedeutet.
test("Modifier stechen auch auf dem Handy", () => {
  assert.equal(grundart({ shiftKey: true }, { mobil: true }), "menue")
  assert.equal(grundart({ metaKey: true }, { mobil: true }), "browser")
})

// Ohne Angabe bleibt alles wie am Schreibtisch — ein Aufrufer, der die Frage
// nicht durchreicht, aendert damit nichts.
test("ohne Angabe gilt der Schreibtisch", () => {
  assert.equal(grundart({}), "ersetzen")
  assert.equal(grundart({}, {}), "ersetzen")
})

// #2054: „Schlichter Klick" und „ersetzen" sind seitdem zweierlei — die
// Seitenleisten-Zeile fragt das eine, der Stapel das andere.
test("ohneModifier fragt nur nach Tasten, nicht nach der Wirkung", () => {
  assert.equal(ohneModifier({}), true)
  assert.equal(ohneModifier(undefined), true)
  assert.equal(ohneModifier({ shiftKey: true }), false)
  assert.equal(ohneModifier({ metaKey: true }), false)
  assert.equal(ohneModifier({ ctrlKey: true }), false)
  assert.equal(ohneModifier({ altKey: true }), true, "Alt ist seit #1509 kein Modifier mehr")
})
