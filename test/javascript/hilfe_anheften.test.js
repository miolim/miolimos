// #2847 (aus immoOS #1722 übernommen): angeheftete Hilfe — Zustand und
// Zielbestimmung ohne DOM.
import { test } from "node:test"
import assert from "node:assert/strict"
import { hilfeAngeheftet, hilfeAnheften, hilfeArtAusKennung, angehefteteHilfeZiel } from "../../app/javascript/lib/hilfe_anheften.js"

const speicher = () => {
  const m = new Map()
  return { getItem: (k) => m.get(k) ?? null, setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k) }
}

test("an und aus je Speicher (Browser-Tab)", () => {
  const s = speicher()
  assert.equal(hilfeAngeheftet(s), false)
  hilfeAnheften(true, s)
  assert.equal(hilfeAngeheftet(s), true)
  hilfeAnheften(false, s)
  assert.equal(hilfeAngeheftet(s), false)
})

test("ein Speicher, der wirft (privater Modus), ist einfach aus", () => {
  const kaputt = { getItem: () => { throw new Error("nein") }, setItem: () => { throw new Error("nein") } }
  assert.equal(hilfeAngeheftet(kaputt), false)
  assert.doesNotThrow(() => hilfeAnheften(true, kaputt))
})

test("die Hilfe folgt Art und Reiter der letzten Card", () => {
  assert.equal(angehefteteHilfeZiel("ki", "communication", "help:ki.master_data"), "help:ki.communication")
  assert.equal(angehefteteHilfeZiel("ki.master_data", null, "help:task"), "help:ki")
  assert.equal(angehefteteHilfeZiel("task", null, "help:task"), null, "stimmt schon — nichts tun")
  assert.equal(angehefteteHilfeZiel("", "x", "help:a"), null)
})

test("Art aus der Stack-Kennung — wie HilfeHelper#hilfe_schluessel", () => {
  assert.equal(hilfeArtAusKennung("task:13"), "task")
  assert.equal(hilfeArtAusKennung("list:tasks"), "list:tasks")
  assert.equal(hilfeArtAusKennung("list:topic:beispiel"), "list")
  assert.equal(hilfeArtAusKennung("settings:agents"), "settings:agents")
  assert.equal(hilfeArtAusKennung("settingssub:users:5:edit"), "settingssub:users")
  assert.equal(hilfeArtAusKennung("1510c1c5-eaef-4e48-8330-e14df6047d43"), "ki")
  assert.equal(hilfeArtAusKennung(""), null)
})
