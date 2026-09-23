// #1695 (Hans): „Zum Dashboard hinzufügen" — die Card gehört in den
// DB-Snapshot des Dashboards, nicht in Browser-Keys, die niemand mehr liest.
import { test } from "node:test"
import assert from "node:assert/strict"
import { juengsteTokens, dashboardAnhangSnapshot, DASHBOARD_DEFAULT_TOKEN } from "../../app/javascript/lib/dashboard_anhang.js"

const eintrag = (tokens, savedAt, extra = {}) => ({ trail: [["list:dashboard"], tokens], current: 1, savedAt, ...extra })

test("der jüngste Snapshot gewinnt — gepinnt oder nicht", () => {
  const entries = [
    eintrag(["list:dashboard", "task:1"], "2026-09-20T10:00:00Z", { pinned: true }),
    eintrag(["list:dashboard", "task:2"], "2026-09-23T10:00:00Z"),
  ]
  assert.deepEqual(juengsteTokens(entries), ["list:dashboard", "task:2"])
})

test("ohne Snapshot beginnt der Stack mit der Dashboard-Liste", () => {
  assert.deepEqual(dashboardAnhangSnapshot([], "task:1694"),
                   { trail: [[DASHBOARD_DEFAULT_TOKEN, "task:1694"]], current: 0 })
  assert.deepEqual(dashboardAnhangSnapshot(null, "task:1694").trail[0][0], DASHBOARD_DEFAULT_TOKEN)
})

test("die Card kommt hinten an den zuletzt offenen Dashboard-Stack", () => {
  const entries = [eintrag(["list:dashboard", "task:7"], "2026-09-23T10:00:00Z")]
  assert.deepEqual(dashboardAnhangSnapshot(entries, "task:1694"),
                   { trail: [["list:dashboard", "task:7", "task:1694"]], current: 0 })
})

test("steht die Card schon im Stack, gibt es nichts zu schreiben", () => {
  const entries = [eintrag(["list:dashboard", "task:1694"], "2026-09-23T10:00:00Z")]
  assert.equal(dashboardAnhangSnapshot(entries, "task:1694"), null)
  assert.equal(dashboardAnhangSnapshot(entries, ""), null)
})

test("ein leerer oder kaputter Trail wird übersprungen", () => {
  const entries = [
    { trail: [[]], current: 0, savedAt: "2026-09-23T12:00:00Z" },
    { trail: "kaputt", current: 0, savedAt: "2026-09-23T11:00:00Z" },
    eintrag(["list:dashboard", "task:3"], "2026-09-22T10:00:00Z"),
  ]
  assert.deepEqual(juengsteTokens(entries), ["list:dashboard", "task:3"])
})
