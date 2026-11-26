// #2512 (Hans): Eine Card kann an einer anderen HÄNGEN — die Antwort-Card an
// ihrer Aufgabe. Markiert wird das mit `data-haengt-an="<data-uuid des Wirts>"`.
// Wirt und Anhängsel bilden einen BLOCK: Das Anhängsel steht direkt rechts vom
// Wirt, wird nicht vom „Klick ersetzt rechts“ des Wirts verdrängt, wandert beim
// Verschieben mit und geht mit zu, wenn der Wirt geschlossen wird.
//
// Hier steht nur die Regel, ohne DOM: Die Funktionen nehmen Objekte mit
// `dataset.uuid` / `dataset.haengtAn` — im Browser die Card-Elemente, im Test
// schlichte Objekte (`node --test test/javascript/`).
//
// Ein Anhängsel, dessen Wirt nicht im Stapel steht, ist eine gewöhnliche Card.

const wirtVon = (card, cards) => {
  const ziel = card?.dataset?.haengtAn
  return ziel ? cards.find(c => c !== card && c.dataset.uuid === ziel) || null : null
}

// Die Anhängsel einer Card, in Stapel-Reihenfolge.
export function anhaengsel(cards, wirt) {
  return cards.filter(c => c !== wirt && c.dataset.haengtAn && c.dataset.haengtAn === wirt.dataset.uuid)
}

// Auswahl plus die Anhängsel jeder ausgewählten Card — in Stapel-Reihenfolge,
// ohne Doppel. Für Schließen und „Klick ersetzt rechts“.
export function mitAnhaengseln(auswahl, cards) {
  const menge = new Set(auswahl)
  auswahl.forEach(w => anhaengsel(cards, w).forEach(a => menge.add(a)))
  return cards.filter(c => menge.has(c))
}

// Der Stapel in Blöcken: [[Wirt, Anhängsel…], [Card], …]. Ein Anhängsel steht
// im Block seines Wirts, auch wenn es im Stapel (noch) woanders steht.
export function bloecke(cards) {
  const ergebnis = []
  cards.forEach(c => {
    if (wirtVon(c, cards)) return
    ergebnis.push([c, ...anhaengsel(cards, c)])
  })
  return ergebnis
}

// Die letzte Card des Blocks, zu dem `card` gehört — dahinter wird eingefügt,
// was rechts neben `card` aufgehen soll.
export function blockEnde(card, cards) {
  const block = bloecke(cards).find(b => b.includes(card))
  return block ? block[block.length - 1] : card
}
