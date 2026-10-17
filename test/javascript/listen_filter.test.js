// #1853 Punkt 2 (Hans): Umschalter Alle / Stack im Aufgaben-Reiter.
// Geprüft wird die reine Entscheidung je Zeile — zwei Regeln greifen
// zusammen (Suchbegriff und Stapel-Modus).
import { test } from "node:test"
import assert from "node:assert/strict"
import { zeileSichtbar } from "../../app/javascript/lib/listen_filter.js"

const offene = new Set(["task:1", "task:2"])

test("ohne Modus und ohne Suche bleibt alles sichtbar", () => {
  assert.equal(zeileSichtbar({ text: "Irgendwas", kennung: "task:9" }, {}), true)
})

test("der Suchbegriff filtert unabhaengig vom Modus", () => {
  assert.equal(zeileSichtbar({ text: "Rechnung schreiben" }, { q: "rech" }), true)
  assert.equal(zeileSichtbar({ text: "Rechnung schreiben" }, { q: "miete" }), false)
})

test("im Stapel-Modus bleibt nur, was offen ist", () => {
  assert.equal(zeileSichtbar({ text: "A", kennung: "task:1" }, { nurStapel: true, offene }), true)
  assert.equal(zeileSichtbar({ text: "B", kennung: "task:7" }, { nurStapel: true, offene }), false)
})

test("beide Regeln muessen zutreffen", () => {
  assert.equal(zeileSichtbar({ text: "Miete", kennung: "task:1" },
                             { q: "miete", nurStapel: true, offene }), true)
  // im Stapel, aber kein Treffer
  assert.equal(zeileSichtbar({ text: "Miete", kennung: "task:1" },
                             { q: "rech", nurStapel: true, offene }), false)
  // Treffer, aber nicht im Stapel
  assert.equal(zeileSichtbar({ text: "Miete", kennung: "task:7" },
                             { q: "miete", nurStapel: true, offene }), false)
})

// Der Modus darf nie eine Liste leeren, die gar keinen Stapel neben sich hat
// (Vollansicht) — sonst sähe man ohne jeden Hinweis nichts mehr.
test("ohne Stapel in Sicht blendet der Modus nichts aus", () => {
  assert.equal(zeileSichtbar({ text: "A", kennung: "task:7" },
                             { nurStapel: true, offene: null }), true)
})

// Eine Zeile, die zu keiner Card gehört (Leerzeile, Zwischenüberschrift).
test("eine Zeile ohne Kennung ist vom Modus nicht betroffen", () => {
  assert.equal(zeileSichtbar({ text: "Keine Aufgaben", kennung: null },
                             { nurStapel: true, offene }), true)
})

test("leere Angaben kippen die Entscheidung nicht", () => {
  assert.equal(zeileSichtbar(), true)
  assert.equal(zeileSichtbar({}, { nurStapel: true, offene }), true)
})
