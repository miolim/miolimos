// #2846 (aus immoOS #2309): Stapel, die mit einer einzelnen Card beginnen,
// merken sich unter dieser Card — die Zuletzt-Einträge holen sie zurück.
import { test } from "node:test"
import assert from "node:assert/strict"
import { einstiegskarte, kartenSchluessel, kartenStapelMerken, adresseMitKartenStapel }
  from "../../app/javascript/lib/stack_merkplatz_karte.js"

const speicher = () => {
  const s = new Map()
  return { lies: (k) => s.get(k) ?? null, schreib: (k, v) => s.set(k, v), s }
}

test("Eingangs-Card: die erste Card; eine Liste vorn zählt nicht", () => {
  assert.equal(einstiegskarte(["task:7", "ki:abc"]), "task:7")
  assert.equal(einstiegskarte(["list:persons", "ki:abc"]), null)
  assert.equal(einstiegskarte([]), null)
})

test("der Aufrufer reicht die Reiter-Regel herein", () => {
  const ohneReiter = (t) => t.split(".")[0]
  assert.equal(einstiegskarte(["person:7.kontakte", "task:3"], ohneReiter), "person:7")
})

test("der Stapel wird unter seiner Eingangs-Card gemerkt — Sitzung und dauerhaft", () => {
  const sp = speicher()
  kartenStapelMerken(["task:7", "ki:abc", "topic:x"], sp.schreib)
  assert.equal(sp.lies(kartenSchluessel("task:7")), "task:7,ki:abc,topic:x")
  assert.equal(sp.lies(kartenSchluessel("task:7", true)), "task:7,ki:abc,topic:x")
})

test("der Zuletzt-Eintrag öffnet den gemerkten Stapel statt nur der Card", () => {
  const sp = speicher()
  kartenStapelMerken(["task:7", "ki:abc"], sp.schreib)
  assert.equal(adresseMitKartenStapel("/dashboard?stack=task%3A7", "task:7", sp.lies),
               "/dashboard?stack=task%3A7%2Cki%3Aabc")
})

test("nichts gemerkt oder ein Stand einer anderen Card: die Adresse bleibt", () => {
  const sp = speicher()
  assert.equal(adresseMitKartenStapel("/dashboard?stack=task%3A7", "task:7", sp.lies),
               "/dashboard?stack=task%3A7")
  sp.schreib(kartenSchluessel("task:7"), "task:8,ki:abc")
  assert.equal(adresseMitKartenStapel("/dashboard?stack=task%3A7", "task:7", sp.lies),
               "/dashboard?stack=task%3A7", "ein fremder Stand darf nicht geöffnet werden")
})

test("eine Liste vorn wird hier nicht gemerkt (das macht lib/stack_merkplatz)", () => {
  const sp = speicher()
  assert.equal(kartenStapelMerken(["list:tasks", "task:5"], sp.schreib), null)
  assert.equal(sp.s.size, 0)
})
