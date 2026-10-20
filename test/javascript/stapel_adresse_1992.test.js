// #1992 V1 (Hans): „Wenn der Stack einmal geladen ist, … kann er dann
// schneller geladen werden?" Der Grund, warum heute nichts wiederverwendet
// wird: Verlassen wird `/topics/x?stack=…`, zurück führt der Eintrag der
// Seitenleiste auf `/topics/x`. Zwei Adressen, also kein Treffer — und der
// Server rendert nur die Einstiegs-Card.
//
// Geprüft wird die reine Funktion, die den gemerkten Stapel in die Adresse
// schreibt. Kein DOM, kein Speicher: `lies` kommt von außen.
import { test } from "node:test"
import assert from "node:assert/strict"
import { adresseMitStapel } from "../../app/javascript/lib/stack_merkplatz.js"

const STAND = "list:topic:zuria:agent,task:1,task:2"
const speicher = {
  "stack./topics/zuria@list:topic:zuria": STAND,
  "stack.last./topics/alt@list:topic:alt": "list:topic:alt,task:9"
}
const lies = (k) => speicher[k] || null

test("der gemerkte Stapel landet in der Adresse", () => {
  const adresse = adresseMitStapel("/topics/zuria", "list:topic:zuria", lies)
  assert.equal(new URL(adresse, "http://x").searchParams.get("stack"), STAND)
})

// #434: Nach einem Browser-Neustart ist der Sitzungsspeicher leer — dann
// zählt der dauerhafte Platz. Beide Schlüssel müssen gefragt werden.
test("auch der dauerhafte Merkplatz zaehlt", () => {
  const adresse = adresseMitStapel("/topics/alt", "list:topic:alt", lies)
  assert.equal(new URL(adresse, "http://x").searchParams.get("stack"), "list:topic:alt,task:9")
})

test("ohne gemerkten Stand bleibt die Adresse, wie sie war", () => {
  assert.equal(adresseMitStapel("/topics/neu", "list:topic:neu", lies), "/topics/neu")
})

// Eine Adresse, die schon einen Stapel nennt, ist eine Aussage — sie darf
// nicht überschrieben werden (geteilter Link, Verlauf, Lesezeichen).
test("eine Adresse mit Stapel wird nicht angefasst", () => {
  assert.equal(adresseMitStapel("/topics/zuria?stack=task:5", "list:topic:zuria", lies),
               "/topics/zuria?stack=task:5")
})

// Der Stand gehört zur Liste, nicht zum Pfad: Ein fremder Stapel darf nicht
// in die Adresse geraten (die Fehlerklasse aus #1850).
test("ein Stand einer anderen Liste wird nicht uebernommen", () => {
  const fremd = { "stack./knowledge_items@list:persons": "list:knowledge_items,x" }
  assert.equal(adresseMitStapel("/knowledge_items", "list:persons", (k) => fremd[k] || null),
               "/knowledge_items")
})

// Reiter-Varianten derselben Themen-Liste sind dieselbe Liste (#1918/#1927) —
// der gemerkte Stand beginnt hier mit `:agent`, der Eintrag nennt den Kern.
test("der Reiter im gemerkten Stand stoert nicht", () => {
  assert.notEqual(adresseMitStapel("/topics/zuria", "list:topic:zuria", lies), "/topics/zuria")
})

test("unbrauchbare Eingaben liefern die Adresse zurueck", () => {
  assert.equal(adresseMitStapel("/topics/zuria", null, lies), "/topics/zuria")
  assert.equal(adresseMitStapel("/topics/zuria", "list:topic:zuria", null), "/topics/zuria")
  assert.equal(adresseMitStapel("", "list:topic:zuria", lies), "")
})
