// #1916 (Hans): Cards per Taste fokussieren — die Zuordnung Tastenlage ↔
// Stapelposition als reine Funktion, hier ohne DOM geprüft.
import { test } from "node:test"
import assert from "node:assert/strict"
import {
  markeFuerIndex, indexFuerCode, TASTEN_CODES, TASTEN_BESCHRIFTUNG
} from "../../app/javascript/lib/stack_tastenmarken.js"

test("die Reihe laeuft 1 bis 9, dann 0, dann die Zeile darunter", () => {
  assert.equal(markeFuerIndex(0), "1")
  assert.equal(markeFuerIndex(8), "9")
  assert.equal(markeFuerIndex(9), "0", "nach der 9 kommt die 0 — wie auf der Tastatur")
  assert.equal(markeFuerIndex(10), "q")
  assert.equal(markeFuerIndex(19), "p")
})

test("jenseits der Reihe gibt es keine Marke", () => {
  assert.equal(markeFuerIndex(20), null)
  assert.equal(markeFuerIndex(99), null)
})

test("unsinnige Eingaben ergeben keine Marke", () => {
  assert.equal(markeFuerIndex(-1), null)
  assert.equal(markeFuerIndex(1.5), null)
  assert.equal(markeFuerIndex(undefined), null)
})

test("beide Reihen sind gleich lang und zwanzig Plaetze", () => {
  assert.equal(TASTEN_CODES.length, 20)
  assert.equal(TASTEN_BESCHRIFTUNG.length, 20)
})

// Der eigentliche Grund für `code` statt `key`: Die Lage ist auf jedem
// Tastaturlayout dieselbe, das Zeichen nicht. Auf einer amerikanischen
// Tastatur liefert dieselbe Taste ein `y`, auf einer französischen sitzt an
// der Stelle etwas ganz anderes.
test("die Tasten werden an ihrer Lage erkannt, nicht am Zeichen", () => {
  assert.equal(indexFuerCode("Digit1", 5), 0)
  assert.equal(indexFuerCode("KeyQ", 15), 10)
  // Dieselbe physische Taste heißt auf US-Tastaturen „y" — die Lage bleibt KeyZ.
  assert.equal(indexFuerCode("KeyZ", 20), 15)
  // Und ein Zeichen allein ist keine Lage.
  assert.equal(indexFuerCode("z", 20), null)
  assert.equal(indexFuerCode("1", 20), null)
})

test("Tasten ausserhalb der Reihe meinen keine Card", () => {
  assert.equal(indexFuerCode("KeyA", 20), null)
  assert.equal(indexFuerCode("KeyG", 20), null, "g ist die Vorsilbe fuer g c / g d")
  assert.equal(indexFuerCode("Slash", 20), null)
})

// Ohne diese Grenze griffe Taste `5` bei drei offenen Karten ins Leere, und
// der Fokus stünde plötzlich nirgends.
test("eine Taste jenseits der offenen Karten greift nicht", () => {
  assert.equal(indexFuerCode("Digit5", 3), null)
  assert.equal(indexFuerCode("Digit3", 3), 2, "die letzte offene Karte zaehlt noch")
  assert.equal(indexFuerCode("KeyQ", 10), null, "q braucht eine elfte Karte")
  assert.equal(indexFuerCode("KeyQ", 11), 10)
})

test("ohne Anzahl gibt es keine Zuordnung", () => {
  assert.equal(indexFuerCode("Digit1", undefined), null)
  assert.equal(indexFuerCode("Digit1", 0), null)
})

// Hin und zurück muss zusammenpassen, sonst zeigt der Rücken eine Taste, die
// etwas anderes trifft.
test("Marke und Taste gehoeren zur selben Position", () => {
  for (let i = 0; i < TASTEN_CODES.length; i++) {
    assert.equal(indexFuerCode(TASTEN_CODES[i], 20), i)
    assert.equal(markeFuerIndex(i), TASTEN_BESCHRIFTUNG[i])
  }
})
