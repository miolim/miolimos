// immoOS #1683: Welchen Marker bietet der Beschriftungs-Modus an? Läuft ohne
// DOM — Elemente sind Attrappen mit closest/querySelector.
import { test } from "node:test"
import assert from "node:assert/strict"
import { markerOhneNachfrage } from "../../app/javascript/lib/hilfe_marker_fuer.js"

// `oben`: Selektor → Vorfahr (closest), `unten`: Selektor → Nachfahr (querySelector).
function element({ oben = {}, unten = {} } = {}) {
  return {
    closest: (auswahl) => oben[auswahl] ?? null,
    querySelector: (auswahl) => unten[auswahl] ?? null
  }
}
const reiter = { dataset: { i18nKey: "real_estate.card_tabs.buildings" }, closest: () => null }
const ueberschrift = { dataset: { i18nKey: "real_estate.parcels.title" }, closest: (a) => (a.includes("h2") ? {} : null) }
const haus = { dataset: { icon: "home" } }

test("das Symbol IN einem Reiter liefert den Schlüssel des Reiters, nicht das nackte Bild", () => {
  const svg = element({ oben: { "[data-i18n-key]": reiter, "[data-icon]": haus } })
  assert.equal(markerOhneNachfrage(svg), ":feld:real_estate.card_tabs.buildings:")
})

test("ein Bedienelement aus dem Katalog geht allem vor", () => {
  const svg = element({ oben: { "[data-ui-icon]": { dataset: { uiIcon: "baum_aufklappen" } },
                                "[data-i18n-key]": reiter, "[data-icon]": haus } })
  assert.equal(markerOhneNachfrage(svg), ":ui:baum_aufklappen:")
})

test("ein nacktes Symbol (Zähler, Ebenen-Symbol) bleibt :icon:", () => {
  assert.equal(markerOhneNachfrage(element({ oben: { "[data-icon]": haus } })), ":icon:home:")
  // … auch wenn irgendwo UNTERHALB des überfahrenen Kastens etwas Benanntes liegt
  const zeile = element({ unten: { "[data-icon]": haus, "[data-i18n-key]": reiter } })
  assert.equal(markerOhneNachfrage(zeile), ":icon:home:")
})

test("eine benannte Überschrift wird zum Bereich", () => {
  assert.equal(markerOhneNachfrage(element({ oben: { "[data-i18n-key]": ueberschrift } })),
               ":bereich:real_estate.parcels.title:")
})

test("ohne alles: nichts — dann fragt der Modus den Server", () => {
  assert.equal(markerOhneNachfrage(element()), null)
  assert.equal(markerOhneNachfrage(null), null)
})
