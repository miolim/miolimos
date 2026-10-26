// #2085: Welches Thema aus dem Stapel bestimmt den Bot-Knopf der
// Schnellanlage? Hans' Regel: das am weitesten rechts liegende Thema mit
// Agent. Die Fälle hier sind die, in denen sich eine falsche Regel verrät.
import { test } from "node:test"
import assert from "node:assert/strict"
import { themaKennung, themaFuerBot } from "../../app/javascript/lib/quickadd_bot_preset.js"

test("Kürzel aus den beiden Kennungsformen lesen", () => {
  assert.equal(themaKennung("topic:normfunktion"), "normfunktion")
  assert.equal(themaKennung("list:topic:normfunktion"), "normfunktion")
  assert.equal(themaKennung("list:topic:normfunktion:tasks"), "normfunktion")
  assert.equal(themaKennung("list:topic:normfunktion-test:agent"), "normfunktion-test")
})

test("was kein Thema ist, liefert null", () => {
  assert.equal(themaKennung("task:2085"), null)
  assert.equal(themaKennung("list:tasks"), null)
  assert.equal(themaKennung("help:topic.tasks"), null)
  assert.equal(themaKennung(""), null)
  assert.equal(themaKennung(null), null)
  assert.equal(themaKennung(undefined), null)
})

test("ohne Thema im Stapel: kein Bot", () => {
  assert.equal(themaFuerBot(["list:tasks", "task:17"], () => true), null)
  assert.equal(themaFuerBot([], () => true), null)
  assert.equal(themaFuerBot(undefined, () => true), null)
})

test("Thema ohne Agent zählt nicht", () => {
  assert.equal(themaFuerBot(["list:topic:ohne-agent"], () => false), null)
})

// Der Kern von Hans' Regel.
test("bei mehreren Themen gewinnt das rechte", () => {
  const kennungen = ["list:topic:links", "task:5", "list:topic:rechts:tasks"]
  assert.equal(themaFuerBot(kennungen, () => true), "rechts")
})

// Und zwar das rechte MIT Agent — ein rechtes ohne Agent darf das linke
// nicht verdecken.
test("das rechte ohne Agent überspringt auf das linke mit Agent", () => {
  const kennungen = ["list:topic:mit-agent", "list:topic:ohne-agent"]
  const hatAgent = (slug) => slug === "mit-agent"
  assert.equal(themaFuerBot(kennungen, hatAgent), "mit-agent")
})

test("gemischte Kennungen stören nicht", () => {
  const kennungen = ["list:tasks", "list:topic:a", "task:9", "help:x", "list:topic:b:agent"]
  const hatAgent = (slug) => slug === "a" || slug === "b"
  assert.equal(themaFuerBot(kennungen, hatAgent), "b")
})

// Vorgabewerte: Ohne Prädikat ist nichts maßgeblich — lieber kein Knopf als
// ein falscher.
test("ohne Agent-Prüfung ist nichts maßgeblich", () => {
  assert.equal(themaFuerBot(["list:topic:a"]), null)
})
