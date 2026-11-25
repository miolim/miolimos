// #2491: Fundstellen eines Suchbegriffs in einer offenen Card hervorheben —
// für Treffer im Suchbereich „Stack“, wo der Klick nur zur schon offenen Card
// springt.
//
// Über die CSS Custom Highlight API: Sie malt Bereiche an, OHNE das Markup zu
// ändern. Eingefügte <mark>-Elemente überlebten keinen Turbo-Morph und kämen
// den Controllern in die Quere, die den Card-Inhalt selbst umbauen (siehe
// #2002). Kennt der Browser die Schnittstelle nicht, bleibt es beim Sprung.
const NAME = "suchtreffer"
const MAX  = 200

export function woerter(begriff) {
  return String(begriff || "")
    .toLowerCase()
    .split(/[\s"]+/)
    .map((w) => w.replace(/^-/, ""))
    .filter((w) => w.length >= 2)
}

export function markeLoeschen() {
  if (typeof CSS !== "undefined" && CSS.highlights) CSS.highlights.delete(NAME)
}

// Gibt die Zahl der markierten Stellen zurück (0 = nichts gefunden oder
// Schnittstelle fehlt). Rollt die erste Stelle ins Bild, wenn `rollen`.
export function markiere(card, begriff, { rollen = true } = {}) {
  if (!card || typeof CSS === "undefined" || !CSS.highlights || typeof Highlight === "undefined") return 0
  const suchen = woerter(begriff)
  if (!suchen.length) return 0
  const bereiche = []
  const lauf = document.createTreeWalker(card, NodeFilter.SHOW_TEXT, {
    acceptNode(knoten) {
      const el = knoten.parentElement
      if (!el || el.closest("script, style, textarea, [hidden]")) return NodeFilter.FILTER_REJECT
      return NodeFilter.FILTER_ACCEPT
    }
  })
  while (lauf.nextNode() && bereiche.length < MAX) {
    const text = lauf.currentNode.nodeValue.toLowerCase()
    for (const wort of suchen) {
      let ab = 0
      while (bereiche.length < MAX) {
        const i = text.indexOf(wort, ab)
        if (i < 0) break
        const r = new Range()
        r.setStart(lauf.currentNode, i)
        r.setEnd(lauf.currentNode, i + wort.length)
        bereiche.push(r)
        ab = i + wort.length
      }
    }
  }
  markeLoeschen()
  if (!bereiche.length) return 0
  CSS.highlights.set(NAME, new Highlight(...bereiche))
  if (rollen) {
    // Die erste SICHTBARE Stelle: eingeklappte Bereiche haben keine Fläche.
    const erste = bereiche.find((r) => r.getClientRects().length > 0)
    erste?.startContainer.parentElement?.scrollIntoView({ block: "center", behavior: "smooth" })
  }
  return bereiche.length
}
