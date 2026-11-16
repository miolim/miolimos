// #2367 (Hans): „In neuem Stack öffnen" — „bitte den gemerkten Stack
// aufrufen, nicht neu bauen".
import { test } from "node:test"
import assert from "node:assert/strict"
import { neuerStackKarten } from "../../app/javascript/lib/stack_merkplatz.js"

test("eine Card ohne Liste: nur diese Card", () => {
  assert.deepEqual(neuerStackKarten("task:5", "list:tasks,task:7"), [ "task:5" ])
})

test("eine Liste mit gemerktem Stapel: der Stapel", () => {
  assert.deepEqual(neuerStackKarten("list:tasks", "list:tasks,task:7,task:8"),
                   [ "list:tasks", "task:7", "task:8" ])
})

test("eine Liste ohne oder mit fremdem Stapel: nur die Liste", () => {
  assert.deepEqual(neuerStackKarten("list:tasks", null), [ "list:tasks" ])
  assert.deepEqual(neuerStackKarten("list:tasks", "list:persons,ki-1"), [ "list:tasks" ])
})

test("Themen-Reiter: derselbe Stapel, der geklickte Reiter gilt (#1927)", () => {
  assert.deepEqual(neuerStackKarten("list:topic:x:knowledge", "list:topic:x,task:1"),
                   [ "list:topic:x:knowledge", "task:1" ])
  assert.deepEqual(neuerStackKarten("list:topic:x", "list:topic:x:agent,task:1"),
                   [ "list:topic:x:agent", "task:1" ], "ohne Reiter im Klick bleibt der gemerkte")
})

test("leeres Ziel: nichts", () => {
  assert.deepEqual(neuerStackKarten("", "list:tasks"), [])
})
