// #2491: Bereich der Suche — was der Stack hergibt, Bereichstext, Payload.
// Der Payload muss zeichengleich zu SearchQuery.encode_payload (Ruby) sein;
// die Gegenprobe steht in test/queries/search_bereich_2491_test.rb.
import { test } from "node:test"
import assert from "node:assert/strict"
import { stackLage, gueltigerBereich, bereichText, suchPayload, b64url, naechsterBereich }
  from "../../app/javascript/lib/such_bereich.js"

test("Projekt nur, wenn die ERSTE Card eine Projekt-Card ist", () => {
  assert.equal(stackLage(["topic:ihfs", "task:1"]).projekt, "ihfs")
  assert.equal(stackLage(["list:topic:ihfs", "task:1"]).projekt, "ihfs")
  assert.equal(stackLage(["list:topic:ihfs:tasks", "task:1"]).projekt, "ihfs")
  assert.equal(stackLage(["task:1", "topic:ihfs"]).projekt, "")
  assert.equal(stackLage(["list:tasks", "task:1"]).projekt, "")
  assert.equal(stackLage([]).projekt, "")
})

test("Karten: Einzel-Cards ja, Listen und Ergebnis-Cards nein", () => {
  const lage = stackLage(["list:tasks", "task:7", "0b1e6f0e-1111-2222-3333-444455556666", "list:search:YWJj", "document:3"])
  assert.deepEqual(lage.karten, ["task:7", "0b1e6f0e-1111-2222-3333-444455556666", "document:3"])
})

test("ein Bereich, den der Stack nicht hergibt, faellt auf alles zurueck", () => {
  const ohne = stackLage(["list:tasks"])
  assert.equal(gueltigerBereich("projekt", ohne), "alles")
  assert.equal(gueltigerBereich("stack", ohne), "alles")
  const mit = stackLage(["topic:x", "task:1"])
  assert.equal(gueltigerBereich("projekt", mit), "projekt")
  assert.equal(gueltigerBereich("stack", mit), "stack")
  assert.equal(gueltigerBereich("quatsch", mit), "alles")
})

test("Bereichstext wie SearchQuery.bereich_text", () => {
  const lage = stackLage(["topic:x", "task:1", "task:2"])
  assert.equal(bereichText("alles", lage), "")
  assert.equal(bereichText("projekt", lage), "p:x")
  // Die Projekt-Card selbst ist eine Einzel-Card und zählt im Stack mit.
  assert.equal(bereichText("stack", lage), "s:topic:x,task:1,task:2")
})

test("Payload: Umlaute, kein Komma, Bereich hinter dem Punkt", () => {
  assert.equal(b64url("Grundstück, Meier"), "R3J1bmRzdMO8Y2ssIE1laWVy")
  assert.equal(suchPayload("abc"), "YWJj")
  const p = suchPayload("abc", "s:task:1,task:2")
  assert.equal(p, "YWJj.czp0YXNrOjEsdGFzazoy")
  assert.ok(!p.includes(","))
})

test("Tab wechselt reihum, Umschalt rueckwaerts", () => {
  const angebot = ["alles", "projekt", "stack"]
  assert.equal(naechsterBereich(angebot, "alles"), "projekt")
  assert.equal(naechsterBereich(angebot, "stack"), "alles")
  assert.equal(naechsterBereich(angebot, "alles", true), "stack")
  assert.equal(naechsterBereich(["alles", "stack"], "projekt"), "stack")
})
