// #2847 (aus immoOS #1691 übernommen): Der Reiter einer Card in ihrer
// Adresse — ohne DOM prüfbar.
import { test } from "node:test"
import assert from "node:assert/strict"
import { zerlege, uuidVon, tokenFuer, reiterAusAdresse, tokenDerCard } from "../../app/javascript/lib/stack_reiter.js"
import { listenKern, nenntReiter, passtZurListe } from "../../app/javascript/lib/stack_merkplatz.js"
import { kartenStapelMerken, adresseMitKartenStapel } from "../../app/javascript/lib/stack_merkplatz_karte.js"

const PERSON = "3f2a1b00-1111-2222-3333-444455556666"

test("zerlegen: Endung hinter dem Punkt ist der Reiter, sonst nichts", () => {
  assert.deepEqual(zerlege(`${PERSON}.communication`), { uuid: PERSON, reiter: "communication" })
  assert.deepEqual(zerlege(PERSON), { uuid: PERSON, reiter: null })
  assert.deepEqual(zerlege("list:time_entries.task"), { uuid: "list:time_entries", reiter: "task" })
  assert.deepEqual(zerlege("settingssub:users:5:edit"), { uuid: "settingssub:users:5:edit", reiter: null })
  assert.deepEqual(zerlege("task:7"), { uuid: "task:7", reiter: null })
})

test("Hilfe, Themen-Listen, Tag-Listen und Quellen tragen ihre eigene Form", () => {
  assert.deepEqual(zerlege("help:ki.communication"), { uuid: "help:ki.communication", reiter: null })
  assert.deepEqual(zerlege("list:topic:beispiel:knowledge"), { uuid: "list:topic:beispiel:knowledge", reiter: null })
  assert.deepEqual(zerlege("src:muster.2020"), { uuid: "src:muster.2020", reiter: null }, "Quellen-Slugs dürfen Punkte haben")
  assert.deepEqual(zerlege("list:tag:v1.2"), { uuid: "list:tag:v1.2", reiter: null }, "Tag-Namen ebenso")
  assert.equal(tokenFuer("help:ki.master_data", "x", "y"), "help:ki.master_data")
})

test("a) der erste Reiter steht nicht in der Adresse", () => {
  assert.equal(tokenFuer(PERSON, "master_data", "master_data"), PERSON)
  assert.equal(tokenFuer(PERSON, "communication", "master_data"), `${PERSON}.communication`)
  assert.equal(tokenFuer(PERSON, null, "master_data"), PERSON)
  assert.equal(uuidVon(`${PERSON}.communication`), PERSON)
})

test("der Reiter für eine Card aus der ganzen Adresse", () => {
  const stack = `list:persons,${PERSON}.communication,help:ki.communication`
  assert.equal(reiterAusAdresse(PERSON, stack), "communication")
  assert.equal(reiterAusAdresse("list:persons", stack), null)
  assert.equal(reiterAusAdresse("task:2", stack), null)
  assert.equal(reiterAusAdresse(PERSON, null), null)
})

// Card-Attrappe: äußerste Leiste mit Reitern und einem sichtbaren Panel.
function card(uuid, { reiter = [], offen = null } = {}) {
  const leiste = {
    querySelectorAll: (s) => (s.includes("tab\"]") ? reiter.map((n) => ({ dataset: { name: n } })) : []),
    querySelector: (s) => (s.startsWith(":scope >") && offen ? { dataset: { name: offen } } : null)
  }
  return { dataset: { uuid }, querySelector: (s) => (s.includes("simple-tabs") && reiter.length ? leiste : null) }
}

test("die Adress-Kennung einer Card aus dem DOM", () => {
  const reiter = ["master_data", "invoices", "communication"]
  assert.equal(tokenDerCard(card(PERSON, { reiter, offen: "communication" })), `${PERSON}.communication`)
  assert.equal(tokenDerCard(card(PERSON, { reiter, offen: "master_data" })), PERSON)
  assert.equal(tokenDerCard(card("task:7")), "task:7", "eine Card ohne Reiter")
})

test("Listen mit Reiter hinter dem Punkt sind dieselbe Liste (Merkplatz)", () => {
  assert.equal(listenKern("list:time_entries.task"), "list:time_entries")
  assert.equal(listenKern("list:time_entries"), "list:time_entries")
  assert.ok(nenntReiter("list:time_entries.topic"))
  assert.ok(!nenntReiter("list:time_entries"))
  assert.ok(passtZurListe("list:time_entries.task,task:3", "list:time_entries"))
  assert.equal(listenKern("list:tag:v1.2"), "list:tag:v1.2", "Tag-Namen bleiben, wie sie sind")
})

test("der Karten-Merkplatz (#2846) merkt die Eingangs-Card ohne Reiter", () => {
  const speicher = new Map()
  const karte = kartenStapelMerken([`${PERSON}.communication`, "task:3"], (k, v) => speicher.set(k, v), uuidVon)
  assert.equal(karte, PERSON)
  const adresse = adresseMitKartenStapel(`/knowledge_items?stack=${PERSON}`, PERSON, (k) => speicher.get(k) ?? null, uuidVon)
  assert.equal(new URL(adresse, "http://x").searchParams.get("stack"), `${PERSON}.communication,task:3`)
})
