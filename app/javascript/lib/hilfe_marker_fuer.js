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

  const ui = ziel.closest?.("[data-ui-icon]") || ziel.querySelector?.("[data-ui-icon]")
  if (ui) return `:ui:${ui.dataset.uiIcon}:`

  const benannt = ziel.closest?.("[data-i18n-key]")
  if (benannt) return `:${markerArt(benannt)}:${benannt.dataset.i18nKey}:`

  const symbol = ziel.closest?.("[data-icon]") || ziel.querySelector?.("[data-icon]")
  if (symbol) return `:icon:${symbol.dataset.icon}:`

  const darunter = ziel.querySelector?.("[data-i18n-key]")
  if (darunter) return `:${markerArt(darunter)}:${darunter.dataset.i18nKey}:`

  return null
}
