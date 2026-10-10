// #1918: Wächter über zwei Fassungen derselben Regel.
//
// „Zwei Varianten einer Themen-Liste sind dieselbe Liste" (Reiter-Suffix zählt
// nicht) braucht der Instanz-Zähler am Rücken (#354) UND der Merkplatz des
// Stapels (#1918). Zusammenführen geht nicht: Beide Dateien werden von
// `node --test` direkt geladen, und ein Import über die importmap-Kennung
// („lib/…") ist für Node nicht auflösbar — ein relativer Import wäre im
// Projekt ein neues Muster, das ich nicht ungeprüft einführe.
//
// Deshalb dieser Wächter. Driften die Fassungen auseinander, wird er rot —
// gleiches Vorgehen wie beim JS↔Ruby-Wächter der Stapel-Arten (#1838).
import { test } from "node:test"
import assert from "node:assert/strict"
import { listenKern } from "../../app/javascript/lib/stack_merkplatz.js"
import { BladeStackSpineMixin } from "../../app/javascript/lib/blade_stack_spine.js"

// Echte Kennungen aus dem Stapel, plus die Randfälle.
const KENNUNGEN = [
  "list:topic:bls-alumni",
  "list:topic:bls-alumni:knowledge",
  "list:topic:bls-alumni:persons",
  "list:topic:zuria:waiting",
  "list:topic:a:b",
  "list:topic:",
  "list:tasks",
  "list:knowledge_items",
  "task:1842",
  "3aaf6420-0e73-4df8-8fb3-49c919c6a31c",
  "help:ki.knowledge",
  "",
  null,
  undefined
]

test("beide Fassungen der Listen-Normalisierung stimmen ueberein", () => {
  for (const id of KENNUNGEN) {
    assert.equal(listenKern(id), BladeStackSpineMixin._instanceGroupKey(id),
                 `Fassungen driften bei ${JSON.stringify(id)}`)
  }
})

// Und die Regel selbst, damit der Wächter nicht zwei gleich falsche Fassungen
// bescheinigt.
test("der Reiter faellt weg, alles andere bleibt", () => {
  assert.equal(listenKern("list:topic:bls-alumni:knowledge"), "list:topic:bls-alumni")
  assert.equal(listenKern("list:topic:bls-alumni"), "list:topic:bls-alumni")
  assert.equal(listenKern("list:tasks"), "list:tasks", "andere Listen bleiben unberührt")
  assert.equal(listenKern("task:1842"), "task:1842")
  assert.equal(listenKern(""), "")
  assert.equal(listenKern(null), "")
})
