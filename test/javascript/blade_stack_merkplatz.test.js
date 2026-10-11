// #1850 (aus immoOS #1744): Jede Einstiegsliste merkt sich ihren eigenen
// Stapel. Vorher teilten sich „Wissen" und „Personen" einen Merkplatz (beide
// liegen unter /knowledge_items), und eine Adresse mit `?stack=` gewann immer
// — der gemerkte Stand kam nie zurück.
//
// Getestet wird der Mixin isoliert: Die Methoden hängen nur an
// window.location.pathname und den beiden Storages.
import { test, beforeEach } from "node:test"
import assert from "node:assert/strict"

const sitzung = new Map()
const dauerhaft = new Map()
const shim = (m) => ({
  getItem: k => (m.has(k) ? m.get(k) : null),
  setItem: (k, v) => m.set(k, String(v)),
  removeItem: k => m.delete(k)
})
globalThis.sessionStorage = shim(sitzung)
globalThis.localStorage = shim(dauerhaft)
globalThis.window = { location: { pathname: "/knowledge_items" } }

const M = await import("../../app/javascript/lib/stack_merkplatz.js")

// Der Mixin reicht nur Pfad und Storage durch; geprüft wird die reine Logik.
const PFAD = "/knowledge_items"
const s_key = (liste) => M.sitzungsSchluessel(PFAD, liste)
const d_key = (liste) => M.dauerSchluessel(PFAD, liste)

const z_key = () => M.reiterZeigerSchluessel(PFAD)
const zeiger = () => sitzung.get(z_key()) ?? dauerhaft.get(z_key()) ?? null

// Dieselbe Lesereihenfolge wie im Mixin: Sitzung vor Dauer, eigener Platz vor
// Pfad — und seit #1927 löst der Reiter-Zeiger die Liste ohne Reiter auf.
function gemerkterStand(liste) {
  const lies = (k) => sitzung.get(k) ?? dauerhaft.get(k) ?? null
  if (liste) {
    const ziel = M.leseListe(liste, zeiger())
    const eigen = lies(s_key(ziel)) || lies(d_key(ziel))
    if (eigen) return eigen
    if (ziel !== liste) {
      const direkt = lies(s_key(liste)) || lies(d_key(liste))
      if (direkt) return direkt
    }
    if (M.nenntReiter(liste)) return null
    const alt = lies(s_key(null)) || lies(d_key(null))
    return M.passtZurListe(alt, liste) ? alt : null
  }
  return lies(s_key(null)) || lies(d_key(null))
}

function persist(uuids) {
  const val = uuids.join(",")
  // wie im Mixin: beim Leeren die Liste des bisherigen Standes nehmen
  const liste = M.einstiegsliste(uuids) ||
                (uuids.length ? null : M.einstiegsliste(String(gemerkterStand(null) || "").split(",")))
  const paare = [[s_key(null), d_key(null)]]
  if (liste) paare.push([s_key(liste), d_key(liste)])
  for (const [a, b] of paare) {
    if (uuids.length) { sitzung.set(a, val); dauerhaft.set(b, val) }
    else { sitzung.delete(a); dauerhaft.delete(b) }
  }
  // #1927: Zeiger auf den zuletzt benutzten Reiter.
  if (liste && uuids.length) { sitzung.set(z_key(), liste); dauerhaft.set(z_key(), liste) }
}

const stapel = () => ({
  _einstiegsliste: M.einstiegsliste,
  _sessionKey: (l = null) => s_key(l),
  _lastStackKey: (l = null) => d_key(l),
  _nurEinstieg: M.nurEinstieg,
  _gemerkterStand: gemerkterStand,
  _persistSession: persist
})

beforeEach(() => { sitzung.clear(); dauerhaft.clear() })

test("die Einstiegsliste ist die erste Card, wenn sie eine Liste ist", () => {
  const s = stapel()
  assert.equal(s._einstiegsliste([ "list:persons", "abc" ]), "list:persons")
  assert.equal(s._einstiegsliste([ "abc", "list:persons" ]), null, "nur die erste zählt")
  assert.equal(s._einstiegsliste([]), null)
  assert.equal(s._einstiegsliste(null), null)
})

test("der Schlüssel trägt die Liste, der alte Pfad-Schlüssel bleibt daneben", () => {
  const s = stapel()
  assert.equal(s._sessionKey(), "stack./knowledge_items")
  assert.equal(s._sessionKey("list:persons"), "stack./knowledge_items@list:persons")
  assert.equal(s._lastStackKey("list:persons"), "stack.last./knowledge_items@list:persons")
})

test("Wissen und Personen überschreiben sich nicht mehr", () => {
  const s = stapel()
  s._persistSession([ "list:persons", "p1", "p2" ])
  s._persistSession([ "list:knowledge_items", "k1" ])

  // Jede Liste findet ihren eigenen Stand wieder …
  assert.equal(s._gemerkterStand("list:persons"), "list:persons,p1,p2")
  assert.equal(s._gemerkterStand("list:knowledge_items"), "list:knowledge_items,k1")
})

test("ohne eigenen Merkplatz greift der Pfad-Stand — aber nur bei gleicher Liste", () => {
  const s = stapel()
  // Altbestand: nur der Pfad-Schlüssel, mit Personen-Stapel darin.
  sitzung.set("stack./knowledge_items", "list:persons,p1")

  assert.equal(s._gemerkterStand("list:persons"), "list:persons,p1", "passt zur Liste")
  assert.equal(s._gemerkterStand("list:knowledge_items"), null,
    "fremder Stapel darf NICHT zurückkommen — das war der Fehler")
})

test("ohne Liste bleibt es beim Pfad-Stand", () => {
  const s = stapel()
  sitzung.set("stack./knowledge_items", "abc,def")
  assert.equal(s._gemerkterStand(null), "abc,def")
})

test("der dauerhafte Platz greift, wenn die Sitzung leer ist (Browser-Neustart)", () => {
  const s = stapel()
  s._persistSession([ "list:persons", "p1" ])
  sitzung.clear()   // Sitzung endet
  assert.equal(s._gemerkterStand("list:persons"), "list:persons,p1")
})

test("ein leerer Stapel räumt beide Plätze", () => {
  const s = stapel()
  s._persistSession([ "list:persons", "p1" ])
  s._persistSession([])
  assert.equal(s._gemerkterStand("list:persons"), null)
  assert.equal(s._gemerkterStand(null), null)
})

test("eine Adresse, die NUR die Liste nennt, gilt als Einstieg", () => {
  const s = stapel()
  assert.equal(s._nurEinstieg("list:persons"), "list:persons")
  assert.equal(s._nurEinstieg("list:persons,p1"), null, "mit Card dahinter: echte Adresse")
  assert.equal(s._nurEinstieg("p1"), null, "keine Liste")
  assert.equal(s._nurEinstieg(""), null)
})

// #1918 (Hans): „Wenn die Topic-Card den Stack eröffnet und ich dort
// Wissens-Cards geöffnet habe, dann sind diese nach einem Wechsel wieder
// geschlossen … Aufgaben-Cards bleiben dagegen stehen."
//
// Der Grund ist nicht die Art der Cards, sondern der REITER: Eine Themen-Card
// trägt ihn in der Kennung (`list:topic:<slug>:knowledge`), nur der
// Aufgaben-Reiter kommt ohne Suffix. Beim Wiederaufruf von `/topics/<slug>`
// rendert der Server den Aufgaben-Reiter — und der exakte Vergleich verwarf
// den gemerkten Stand. Im Aufgaben-Reiter stimmten die Kennungen zufällig,
// deshalb blieb dort alles stehen.
test("der Stand kommt zurueck, auch wenn ein anderer Reiter gerendert wird", () => {
  const s = stapel()
  // So, wie Hans ihn verlassen hat: Wissens-Reiter mit zwei Wissens-Cards.
  s._persistSession([ "list:topic:bls-alumni:knowledge", "ki-1", "ki-2" ])
  // Beim Wiederaufruf rendert der Server den Aufgaben-Reiter.
  assert.equal(s._gemerkterStand("list:topic:bls-alumni"),
               "list:topic:bls-alumni:knowledge,ki-1,ki-2")
})

// #1927: Hier hat sich die Erwartung GEÄNDERT. Vorher holte auch ein
// ausdrücklich genannter Reiter den Stand eines anderen — genau das war der
// Verlust: Der fremde Stapel wurde gerendert UND überschrieb beim Speichern
// den eigenen. Ein ausdrücklich genannter Reiter gewinnt jetzt.
test("ein ausdruecklich genannter Reiter holt NICHT den Stand eines anderen", () => {
  const s = stapel()
  s._persistSession([ "list:topic:bls-alumni", "task:1" ])
  assert.equal(s._gemerkterStand("list:topic:bls-alumni:persons"), null)
  // Der Vorgabe-Reiter (ohne Suffix) bekommt ihn weiterhin — über den Zeiger.
  assert.equal(s._gemerkterStand("list:topic:bls-alumni"), "list:topic:bls-alumni,task:1")
})

// Der Fall aus #1927, Hans' Messung: Agenten-Reiter mit Aufgaben-Card, dann
// EIN Besuch im Wissens-Reiter — danach muss der Agenten-Stapel noch da sein.
test("#1927: ein Besuch im anderen Reiter loescht den ersten Stapel nicht", () => {
  const s = stapel()
  s._persistSession([ "list:topic:zuria:agent", "task:1924" ])
  s._persistSession([ "list:topic:zuria:knowledge" ])

  assert.equal(s._gemerkterStand("list:topic:zuria:agent"), "list:topic:zuria:agent,task:1924",
    "der Agenten-Stapel ueberlebt den Reiterwechsel")
  assert.equal(s._gemerkterStand("list:topic:zuria:knowledge"), "list:topic:zuria:knowledge")
  // Ohne Reiter aufgerufen: der zuletzt benutzte Reiter gewinnt (#1918).
  assert.equal(s._gemerkterStand("list:topic:zuria"), "list:topic:zuria:knowledge")
})

test("#1927: der Zeiger fuehrt den Vorgabe-Reiter auf den letzten Stapel", () => {
  const s = stapel()
  s._persistSession([ "list:topic:zuria:agent", "task:1924" ])
  assert.equal(s._gemerkterStand("list:topic:zuria"), "list:topic:zuria:agent,task:1924")
})

// Die Grenze des Zeigers: Er darf nur innerhalb DESSELBEN Themas auflösen.
test("#1927: ein Zeiger auf ein fremdes Thema zieht dessen Stapel nicht herein", () => {
  const s = stapel()
  // Ein fremder Stapel liegt da, und der Zeiger zeigt darauf.
  sitzung.set(s_key("list:topic:anderes:agent"), "list:topic:anderes:agent,task:9")
  sitzung.set(z_key(), "list:topic:anderes:agent")

  assert.equal(s._gemerkterStand("list:topic:zuria"), null,
    "der fremde Stapel darf nicht als Stand von zuria gelten")
})

// Die Grenze bleibt: Ein FREMDES Thema holt seinen Stand nicht.
test("ein anderes Thema bekommt den Stand nicht", () => {
  const s = stapel()
  s._persistSession([ "list:topic:bls-alumni:knowledge", "ki-1" ])
  assert.equal(s._gemerkterStand("list:topic:zuria"), null)
  assert.equal(s._gemerkterStand("list:topic:zuria:knowledge"), null)
})

// Und der Fall, der #1850 ausgelöst hat, darf nicht zurückkommen: „Wissen"
// und „Personen" liegen beide unter /knowledge_items und sind verschiedene
// Listen — kein Reiter desselben Themas.
test("Wissen und Personen bleiben getrennte Listen", () => {
  const s = stapel()
  s._persistSession([ "list:persons", "p1" ])
  assert.equal(s._gemerkterStand("list:knowledge_items"), null)
})
