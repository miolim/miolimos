// immoOS #1683: Welchen Hilfe-Marker liefert der Beschriftungs-Modus für ein
// Element, OHNE den Server zu fragen? Die Reihenfolge ist die ganze Aussage —
// sie stand bis hierher zweimal im Controller (Mouse-over und Klick).
//
//   1. Bedienelement aus dem Katalog        → :ui:<kennung>:
//   2. das Ziel steckt IN einem benannten
//      Element (Reiter, Überschrift, Feld)  → :feld:/:bereich:<schlüssel>:
//   3. ein Symbol                           → :icon:<bild>:
//   4. ein benanntes Element UNTERHALB      → :feld:/:bereich:<schlüssel>:
//
// Stufe 2 ist neu (Hans: „… dass die Icons dort bloß :icon:home: tragen und
// keine Spezifikation?"). Die Reiter einer Card zeigen nur ein Symbol, tragen
// aber ihren Namen als Schlüssel. Weil vorher das Symbol vor dem Schlüssel
// geprüft wurde, bot der Modus `:icon:home:` an — das zeigt auf IRGENDEIN
// Haus-Symbol — statt `:feld:real_estate.card_tabs.buildings:`, das genau
// diesen Reiter meint. Ein nacktes Symbol (Zähler, Ebenen-Symbol in der Liste)
// bleibt `:icon:` — es hat keinen Namen.
export function markerArt(element) {
  return element.closest?.("h1, h2, h3, h4, summary") ? "bereich" : "feld"
}

export function markerOhneNachfrage(ziel) {
  if (!ziel) return null

  // #1947 (Hans): „Der Marker für alle Reiter ist identisch
  // :ui:thema_reiter_waehlen:. Ist das gewollt?" Nein. Ein Katalog-Eintrag
  // nennt eine FUNKTION; dieselbe Funktion tragen alle zwölf Reiter einer
  // Themen-Card, und ein Hilfetext konnte damit keinen EINZELNEN meinen.
  //
  // Die Grenze verläuft dort, wo der Knopf einen eigenen Namen hat: Trägt das
  // Bedienelement SELBST einen Beschriftungsschlüssel, ist der Katalog-Eintrag
  // die Gattung und der Schlüssel das Exemplar — dann gewinnt das Exemplar.
  // Steht der Schlüssel dagegen an einem anderen Element (Vorfahr, Nachbar),
  // bleibt es bei der Regel aus #1683: Das Bedienelement geht vor.
  const ui = ziel.closest?.("[data-ui-icon]") || ziel.querySelector?.("[data-ui-icon]")
  if (ui && !ui.dataset?.i18nKey) return `:ui:${ui.dataset.uiIcon}:`

  // #1926 (aus immoOS #1818): Ein Eingabefeld nennt sich über seinen Schlüssel oder den
  // seiner Beschriftung. Nur einen TEXT (gewählte Option, Platzhalter) muss der
  // Server nachschlagen — dann geht es hier ohne Marker weiter.
  const feld = feldText(ziel)
  if (feld?.schluessel) return `:feld:${feld.schluessel}:`
  if (feld) return null

  const benannt = ziel.closest?.("[data-i18n-key]")
  if (benannt) return `:${markerArt(benannt)}:${benannt.dataset.i18nKey}:`

  const symbol = ziel.closest?.("[data-icon]") || ziel.querySelector?.("[data-icon]")
  if (symbol) return `:icon:${symbol.dataset.icon}:`

  const darunter = ziel.querySelector?.("[data-i18n-key]")
  if (darunter) return `:${markerArt(darunter)}:${darunter.dataset.i18nKey}:`

  return null
}

// #1926 (aus immoOS #1818; Hans dort: „Auswahlfelder … haben keine Marker. Wenn ich sie im
// Beschriftungsmodus anklicke, kommt lediglich ‚Hauptfenster > Karte'" — „b)
// bauen"): Was benennt ein Eingabefeld? Der Marker soll nennen, was man SIEHT.
// Die Reihenfolge:
//   1. eigener Schlüssel am Feld
//   2. seine Beschriftung — <label> (auch umschließend) oder das <dt> vor
//      seinem <dd>: deren Schlüssel, sonst deren Text; sonst die benannte
//      Beschriftung LINKS daneben (Raster „Beschriftung | Feld")
//   3. Auswahlfeld ohne Beschriftung: die GEWÄHLTE Option (Schlüssel/Text) —
//      so lässt sich jede Option einzeln benennen
//   4. Platzhalter, aria-label, title
//   5. eine Auswahlliste (`role=listbox`) mit aria-label — die trägt bei uns
//      derzeit kein Markup, ist aber eine allgemeine ARIA-Regel; sie bleibt
//      drin, damit die Datei zum Fork deckungsgleich bleibt
// → { schluessel } oder { text } (den Schlüssel schlägt der Server nach), sonst null.
const FELD = "input:not([type=hidden]), select, textarea"

export function feldText(ziel) {
  if (!ziel?.closest) return null
  const feld = ziel.closest(FELD)
  const liste = ziel.closest("[role=listbox][aria-label]")
  if (!feld) return liste ? { text: liste.getAttribute("aria-label") } : null

  if (feld.dataset?.i18nKey) return { schluessel: feld.dataset.i18nKey }

  const label = feld.labels?.[0] || feld.closest("label")
  const dt = feld.closest("dd")?.previousElementSibling
  for (const beschriftung of [label, dt?.matches?.("dt") ? dt : null]) {
    if (!beschriftung) continue
    const benannt = beschriftung.dataset?.i18nKey ? beschriftung : beschriftung.querySelector?.("[data-i18n-key]")
    if (benannt) return { schluessel: benannt.dataset.i18nKey }
    const text = textOhneFelder(beschriftung)
    if (text) return { text }
  }

  const nachbar = nachbarBeschriftung(feld)
  if (nachbar?.dataset?.i18nKey) return { schluessel: nachbar.dataset.i18nKey }
  // #1926, eigene Zutat upstream: Der Fork hängt den Schlüssel an die
  // Beschriftung selbst (dort 172 View-Dateien, bei uns 16) — unsere Raster-
  // Beschriftungen sind `<span><%= t("…") %></span>` OHNE Schlüssel. Darum
  // zählt hier auch ihr TEXT; den schlägt der Server nach. Gemessen: ohne das
  // bleiben die Datumsfelder der Rechnungs-Card und das Porto-Auswahlfeld
  // namenlos.
  if (nachbar) {
    const text = textOhneFelder(nachbar)
    if (text) return { text }
  }

  if (feld.tagName === "SELECT") {
    const option = feld.selectedOptions?.[0]
    if (option?.dataset?.i18nKey) return { schluessel: option.dataset.i18nKey }
    const text = (option?.textContent || "").trim()
    if (text) return { text }
  }

  for (const attr of ["placeholder", "aria-label", "title"]) {
    const text = (feld.getAttribute?.(attr) || "").trim()
    if (text) return { text }
  }
  return liste ? { text: liste.getAttribute("aria-label") } : null
}

// Raster-Zeile „<span data-i18n-key>Datum</span><form><input></form>": Die
// Beschriftung steht vor dem Feld oder vor einer seiner Hüllen. Bis zu drei
// Ebenen hinauf; ein Vorgänger, der selbst ein Feld enthält, ist keine
// Beschriftung (dann gehört sie zu jenem Feld).
function nachbarBeschriftung(feld) {
  let el = feld
  for (let ebene = 0; ebene < 3 && el; ebene++) {
    const vor = el.previousElementSibling
    if (vor && !vor.matches?.(FELD) && !vor.querySelector?.(FELD)) {
      const benannt = vor.dataset?.i18nKey ? vor : vor.querySelector?.("[data-i18n-key]")
      if (benannt) return benannt
      // #1926: sonst die unbenannte Beschriftung selbst — aber nur, wenn ihr
      // Text kurz genug ist, um eine Beschriftung zu SEIN (ein ganzer
      // Hinweissatz ist keine; dieselbe Grenze gilt serverseitig).
      const text = textOhneFelder(vor)
      if (text && text.length <= 60) return vor
    }
    el = el.parentElement
    if (!el || el.matches?.("article, section, ul, table, li")) break
  }
  return null
}

// Sichtbarer Text einer Beschriftung ohne die Felder darin (ein <label> kann
// das Feld selbst umschließen).
function textOhneFelder(el) {
  let text = ""
  for (const kind of el.childNodes || []) {
    if (kind.nodeType === 3) text += kind.textContent
    else if (kind.nodeType === 1 && !kind.matches?.("input, select, textarea, option, datalist")) text += textOhneFelder(kind)
  }
  return text.replace(/\s+/g, " ").trim()
}

// „Eingangsrechnung zuordnen …", „Betrag:" — die Beschriftung ohne Auslassung
// und Doppelpunkt, so wie sie in der Übersetzung steht.
//
// immoOS #2389 (Hans: „… haben nicht alle Felder Marker"): Auch eine
// angehängte Einheit fällt weg — „Kaltmiete €", „Fläche m²", „Anteil %",
// „Betrag (€)". Die Übersetzung heißt „Kaltmiete"; mit Einheit fand der
// Server nichts, und das Feld blieb ohne Marker.
export function ohneZusatz(text) {
  return String(text || "")
    .replace(/\s*(…|\.\.\.|:)\s*$/, "")
    .replace(/\s*(\((€|%|m²|m³|kWh)\)|€|%|m²|m³|kWh)\s*$/, "")
    .trim()
}

