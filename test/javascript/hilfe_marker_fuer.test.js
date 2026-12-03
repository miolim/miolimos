// immoOS #1683: Welchen Marker bietet der Beschriftungs-Modus an? Läuft ohne
// DOM — Elemente sind Attrappen mit closest/querySelector.
import { test } from "node:test"
import assert from "node:assert/strict"
import { markerOhneNachfrage, feldText, ohneZusatz } from "../../app/javascript/lib/hilfe_marker_fuer.js"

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

// #1947 (Hans): „Der Marker für alle Reiter ist identisch
// :ui:thema_reiter_waehlen:." Ein Katalog-Eintrag nennt eine FUNKTION — die
// tragen alle zwölf Reiter einer Themen-Card gemeinsam. Trägt der Knopf selbst
// einen Beschriftungsschlüssel, ist der Eintrag die Gattung und der Schlüssel
// das Exemplar; dann gewinnt das Exemplar.
test("#1947: ein selbst benanntes Bedienelement nennt sich beim Namen", () => {
  const reiterKnopf = { dataset: { uiIcon: "thema_reiter_waehlen", i18nKey: "topics.tabs.knowledge" },
                        closest: () => null }
  const svg = element({ oben: { "[data-ui-icon]": reiterKnopf, "[data-i18n-key]": reiterKnopf } })
  assert.equal(markerOhneNachfrage(svg), ":feld:topics.tabs.knowledge:")
})

test("#1947: die Grenze — ein Schlüssel woanders aendert nichts", () => {
  // Der Schlüssel sitzt an einem ANDEREN Element (Vorfahr) — dann bleibt es
  // bei #1683: das Bedienelement geht vor.
  const svg = element({ oben: { "[data-ui-icon]": { dataset: { uiIcon: "baum_aufklappen" } },
                                "[data-i18n-key]": reiter } })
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

// ---------------------------------------------------------------------------
// #1926 (aus immoOS #1818; Hans dort: „Auswahlfelder … haben keine Marker"):
// Was benennt ein EINGABEFELD? Attrappen wie oben, nur mit Beschriftung,
// dd/dt, Optionen und Attributen.
const textknoten = (t) => ({ nodeType: 3, textContent: t })
function knoten({ key, kinder = [], matches = () => false } = {}) {
  return { nodeType: 1, dataset: key ? { i18nKey: key } : {}, childNodes: kinder, matches,
           querySelector: () => null }
}
function feld({ tag = "INPUT", attrs = {}, key, label, dt, option, liste } = {}) {
  const el = {
    tagName: tag, dataset: key ? { i18nKey: key } : {},
    labels: label ? [label] : [],
    selectedOptions: option ? [option] : [],
    getAttribute: (a) => attrs[a] ?? null,
    closest: (sel) => {
      if (sel.startsWith("input")) return el
      if (sel === "label") return label ?? null
      if (sel === "dd") return dt ? { previousElementSibling: dt } : null
      if (sel.startsWith("[role=listbox]")) return liste ?? null
      return null
    },
    querySelector: () => null
  }
  return el
}

test("Auswahlfeld ohne Beschriftung: die gewählte Option — mit Schlüssel sofort als Marker", () => {
  const option = { dataset: { i18nKey: "topics.default_agent_none" }, textContent: "— keiner —" }
  const auswahl = feld({ tag: "SELECT", option })
  assert.deepEqual(feldText(auswahl), { schluessel: "topics.default_agent_none" })
  assert.equal(markerOhneNachfrage(auswahl), ":feld:topics.default_agent_none:")
})

test("Auswahlfeld ohne Schlüssel an der Option: deren Text, den der Server nachschlägt", () => {
  const auswahl = feld({ tag: "SELECT", option: { dataset: {}, textContent: " Offen " } })
  assert.deepEqual(feldText(auswahl), { text: "Offen" })
  assert.equal(markerOhneNachfrage(auswahl), null, "Text → erst nachschlagen, kein Ersatz-Marker")
})

test("die Beschriftung geht der Option vor — Schlüssel oder Text des <label>", () => {
  const option = { dataset: { i18nKey: "x.option" }, textContent: "Offen" }
  const mitSchluessel = { dataset: { i18nKey: "documents.fields.status" }, querySelector: () => null, childNodes: [] }
  assert.deepEqual(feldText(feld({ tag: "SELECT", option, label: mitSchluessel })),
                   { schluessel: "documents.fields.status" })
  const nurText = { dataset: {}, querySelector: () => null,
                    childNodes: [textknoten("Status "), knoten({ matches: (s) => s.includes("select") })] }
  assert.deepEqual(feldText(feld({ tag: "SELECT", option, label: nurText })), { text: "Status" })
})

test("Feld im <dd>: das <dt> davor nennt es", () => {
  const dt = { matches: (s) => s === "dt", dataset: {},
               querySelector: () => ({ dataset: { i18nKey: "documents.fields.infoblock_fields" } }),
               childNodes: [] }
  assert.deepEqual(feldText(feld({ dt })), { schluessel: "documents.fields.infoblock_fields" })
})

test("Raster Beschriftung | Feld: der benannte Vorgänger des Felds oder seiner Hülle", () => {
  const span = { dataset: { i18nKey: "tasks.list_search_placeholder" }, matches: () => false,
                 querySelector: () => null }
  const form = { previousElementSibling: span, parentElement: null, matches: () => false }
  const datum = feld({})
  datum.parentElement = form
  assert.deepEqual(feldText(datum), { schluessel: "tasks.list_search_placeholder" })
  // Enthält der Vorgänger selbst ein Feld, ist er keine Beschriftung — sie
  // gehört dann zu jenem Feld, nicht zu diesem.
  const anderesFeld = { dataset: {}, matches: () => false,
                        querySelector: (s) => (s.startsWith("input") ? {} : { dataset: { i18nKey: "x" } }) }
  const zweites = feld({ attrs: { placeholder: "Notiz" } })
  zweites.parentElement = { previousElementSibling: anderesFeld, parentElement: null, matches: () => false }
  assert.deepEqual(feldText(zweites), { text: "Notiz" })
})

test("nur Platzhalter, aria-label oder title: dieser Text", () => {
  assert.deepEqual(feldText(feld({ attrs: { placeholder: "Suchen …" } })), { text: "Suchen …" })
  assert.deepEqual(feldText(feld({ attrs: { "aria-label": "Suchen" } })), { text: "Suchen" })
  assert.deepEqual(feldText(feld({ attrs: { title: "Fällig am" } })), { text: "Fällig am" })
})

test("ein eigener Schlüssel am Feld geht allem vor", () => {
  assert.deepEqual(feldText(feld({ key: "shared.list_search.placeholder", attrs: { placeholder: "x" } })),
                   { schluessel: "shared.list_search.placeholder" })
})

test("Auswahlliste mit aria-label — die allgemeine ARIA-Regel", () => {
  const zeile = { closest: (sel) => (sel.startsWith("[role=listbox]")
                                      ? { getAttribute: () => "Rechnung zuordnen" } : null) }
  assert.deepEqual(feldText(zeile), { text: "Rechnung zuordnen" })
})

test("kein Feld: nichts", () => {
  assert.equal(feldText({ closest: () => null }), null)
  assert.equal(feldText(null), null)
})

test("ohneZusatz: Auslassung und Doppelpunkt fallen weg", () => {
  assert.equal(ohneZusatz("Rechnung zuordnen …"), "Rechnung zuordnen")
  assert.equal(ohneZusatz("Betrag:"), "Betrag")
  assert.equal(ohneZusatz("Notiz (optional)"), "Notiz (optional)")
  // #2692 (aus immoOS #2389): angehängte Einheiten
  assert.equal(ohneZusatz("Stundensatz €"), "Stundensatz")
  assert.equal(ohneZusatz("Betrag (€)"), "Betrag")
  assert.equal(ohneZusatz("Anteil %:"), "Anteil")
  assert.equal(ohneZusatz("Kappungsgrenze (+20 %)"), "Kappungsgrenze (+20 %)")
})
