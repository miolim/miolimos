import { test } from "node:test"
import assert from "node:assert/strict"
import { iconFuer, schriftFarbe, topicSvg, iconSvg } from "../../app/javascript/lib/tab_icon.js"

test("#2625: Stack-Start bestimmt das Icon", () => {
  assert.equal(iconFuer("list:topic:gedankenpalast"), "topic")
  assert.equal(iconFuer("list:topic:gedankenpalast:kalender"), "topic")
  assert.equal(iconFuer("topic:gedankenpalast"), "topic")
  assert.equal(iconFuer("list:tasks"), "tasks")
  assert.equal(iconFuer("task:2625"), "tasks")
  assert.equal(iconFuer("list:topics"), "folder", "Liste aller Topics ist kein Topic")
  assert.equal(iconFuer("list:tag:foo"), "tag")
  assert.equal(iconFuer("list:tags"), "tag")
  assert.equal(iconFuer("list:knowledge_items"), "knowledge")
  assert.equal(iconFuer("462a1040-78b9-48d0-99f2-13c7f0b22cc0"), "knowledge")
  assert.equal(iconFuer("list:taskswhatever"), null, "kein Präfix-Fehltreffer")
  assert.equal(iconFuer("etwas-unbekanntes"), null)
  assert.equal(iconFuer(""), null)
})

test("Schrift hell auf dunkler, dunkel auf heller Farbe", () => {
  assert.equal(schriftFarbe("#1e3a8a"), "#ffffff")
  assert.equal(schriftFarbe("#fde047"), "#0f172a")
  assert.equal(schriftFarbe("kaputt"), "#ffffff")
})

test("Topic-Quadrat: Farbe, Großbuchstabe, Fallback, maskiert", () => {
  const s = topicSvg("gedankenpalast", "#7c3aed")
  assert.match(s, /fill="#7c3aed"/)
  assert.match(s, />G<\/text>/)
  assert.match(topicSvg("x", "red\" onload=\"x"), /fill="#94a3b8"/)
  assert.match(topicSvg("<b>", "#000000"), />&lt;<\/text>/)
  assert.match(topicSvg("", null), />\?<\/text>/)
  assert.match(iconSvg("<path d=\"M1 1\"/>"), /<path d="M1 1"\/>/)
})
