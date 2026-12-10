// #2847 (aus immoOS #2547 und #1713 übernommen): Wo steht, wovon ein
// Hilfe-Marker spricht? Die Suche, die der hilfe-zeiger (Hilfe-Card → Card)
// seit #1658 macht, ausgelagert — der Hilfe-Modus (Taste H,
// hilfe-modus-Controller) braucht dieselbe Suche, nur je Card. Eine Regel an
// EINER Stelle (vgl. #1716 R2 und #1713 unten).

export function sichtbar(el) {
  if (typeof el.checkVisibility === "function") return el.checkVisibility({ checkVisibilityCSS: true })
  return el.getClientRects().length > 0
}

// Der Text, den das Element SELBST beisteuert — ohne den seiner Kinder.
// Ohne das trifft keine Beschriftung, hinter der noch etwas steht („(optional)",
// ein Zähler, ein Symbol); mit `children.length === 0` fiel sie ganz durch.
export function eigenerText(el) {
  return [...el.childNodes]
    .filter((n) => n.nodeType === Node.TEXT_NODE)
    .map((n) => n.textContent)
    .join(" ")
    .replace(/\s+/g, " ")
    .trim()
}

export function istHilfeKarte(karte) {
  return String(karte?.dataset?.uuid || "").startsWith("help:")
}

function ausserhalbDerHilfe(el) {
  return !istHilfeKarte(el.closest("article.stack-card"))
}

// Die Programm-Cards (alle außer den Hilfe-Cards).
export function programmKarten() {
  return [...document.querySelectorAll("article.stack-card")].filter((c) => !istHilfeKarte(c))
}

// → Liste der Ziele, je Card höchstens eines (dort das sichtbare zuerst).
// immoOS #1713 (Hans dort): „Wäre es möglich, den Zeiger in allen passenden
// Cards des Stacks hervorzuheben" — zwei gleiche Cards, von der linken nur der
// Rücken sichtbar: Vorher traf nur die erste.
//
// `karten`: wo gesucht wird. `seite`: Trifft in keiner Card etwas, wird noch
// der Rest der Seite durchsucht (Kopfleiste, Seitenleiste — #1658 R15).
//
// Die Stufen gelten über ALLE Cards (#1720, aus immoOS #1716 R2; Hans dort:
// „Hier funktioniert es für :bereich:… nicht"): Trifft der Schlüssel
// irgendwo, zählt nur der Schlüssel — ein gleiches Wort in einer Liste
// leuchtet dann nicht mit. In der Hilfe selbst wird nie getroffen, sonst
// zeigte der Klick auf das Wort, auf das gerade gedrückt wurde.
export function findeZiele(art, schluessel, text, { karten = programmKarten(), seite = true } = {}) {
  const sicher = window.CSS?.escape ? CSS.escape(schluessel) : schluessel
  const suchen = (wahl, pruefen = () => true) => {
    const bester = (wurzel) => {
      const alle = [...wurzel.querySelectorAll(wahl)].filter((el) => ausserhalbDerHilfe(el) && pruefen(el))
      return alle.find((el) => sichtbar(el)) || alle[0]
    }
    const jeKarte = karten.map(bester).filter(Boolean)
    if (jeKarte.length || !seite) return jeKarte
    const rest = bester(document.body)
    return rest ? [rest] : []
  }
  const erste = (...stufen) => {
    for (const stufe of stufen) {
      const treffer = stufe()
      if (treffer.length) return treffer
    }
    return []
  }

  if (art === "ui")   return suchen(`[data-ui-icon="${sicher}"]`)
  if (art === "icon") return suchen(`[data-icon="${sicher}"]`)
  if (art !== "feld" && art !== "bereich") return []

  return erste(
    // #1658 R14: der Schlüssel zuerst — dt/label/th/legend tragen `data-i18n-key`.
    () => suchen(`[data-i18n-key="${sicher}"]`),
    // Rückfall: was auf dem Bildschirm steht (eigener Text des Elements).
    () => suchen("label, th, dt, legend, summary, h1, h2, h3, h4, span, div, button, a",
                 (el) => eigenerText(el) === text),
    // #1658 R13: Beschriftung nur als Platzhalter im Eingabefeld.
    () => suchen("input[placeholder], textarea[placeholder]",
                 (el) => el.getAttribute("placeholder").trim() === text),
    // #1658 R16: Icon-Reiter tragen ihren Namen nur im Tooltip.
    () => suchen("[title], [aria-label], [data-label]",
                 (el) => [el.getAttribute("title"), el.getAttribute("aria-label"), el.dataset.label]
                   .some((a) => (a || "").trim() === text))
  )
}

// Liegt die Stelle in einem verborgenen Reiter, wird dieser geöffnet (#1658
// R16); zeigt der Marker auf den Reiter selbst, ebenfalls.
export function reiterOeffnen(el) {
  if (el.matches?.('[data-simple-tabs-target="tab"]')) {
    const leiste = el.closest('[data-controller~="simple-tabs"]')
    const c = leiste && window.Stimulus?.getControllerForElementAndIdentifier(leiste, "simple-tabs")
    if (c && el.dataset.name) { c.zeige(el.dataset.name); return }
  }
  const panel = el.closest('[data-simple-tabs-target="panel"]')
  if (!panel || !panel.dataset.name) return
  const wurzel = panel.closest('[data-controller~="simple-tabs"]')
  if (!wurzel) return
  window.Stimulus?.getControllerForElementAndIdentifier(wurzel, "simple-tabs")?.zeige(panel.dataset.name)
}

// #1720 (aus immoOS #1717): zugeklappte Anlege-Formulare und geschlossene <details> öffnen.
export function aufklappen(el) {
  const formular = el.closest?.("[data-bereich-formular]")
  if (formular) formular.hidden = false
  let details = el.closest?.("details:not([open])")
  while (details) {
    if (!el.closest("summary")?.parentElement?.isSameNode(details)) details.open = true
    details = details.parentElement?.closest("details:not([open])")
  }
}
