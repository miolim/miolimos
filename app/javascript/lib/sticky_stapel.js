// #2325 (Hans): Sticky-Stapel in der Aufgaben-Card. Reine Rechnung, damit
// sie ohne Browser testbar ist (test/javascript/sticky_stapel.test.js).
//
// Vorher standen die Klebe-Höhen als feste Werte im Markup (Titel top:-1rem,
// Antworten-Kopf top-9, Stapel-Zeile top-[calc(2.25rem+39px)]). Ein
// zweizeiliger Titel deckte deshalb den Antworten-Kopf zu, und wo die
// geschätzte Höhe größer war als die echte, schien zwischen zwei klebenden
// Zeilen der Text durch.
//
// Jetzt: Jede klebende Zeile klebt direkt unter der Summe der Zeilen, die zu
// dem Zeitpunkt über ihr kleben MÜSSEN. Das sind genau die früheren klebenden
// Zeilen, deren Klebe-Bereich (ihr Elternelement) sie umfasst: Solange die
// Zeile im Blick ist, ist auch deren Bereich im Blick, also kleben sie.
// Der Kopf einer Antwort zählt deshalb nicht für die nächste Antwort, der
// Titel aber für alles.

// n Einträge in Dokument-Reihenfolge; hoehe(i) in px; umfasst(i, j) sagt, ob
// der Klebe-Bereich von i den Eintrag j enthält. Liefert die top-Werte.
export function stapelOben(n, hoehe, umfasst, basis = 0) {
  const oben = []
  for (let j = 0; j < n; j++) {
    let summe = basis
    for (let i = 0; i < j; i++) {
      const h = hoehe(i)
      if (h > 0 && umfasst(i, j)) summe += h
    }
    oben.push(summe)
  }
  return oben
}

// Freiraum unter dem Inhalt (#2325: „Ein Einklappen … soll Freiraum im
// unteren Bereich schaffen"). Er bleibt nur so groß, wie er gerade im Blick
// gebraucht wird — scrollt man hoch, schrumpft er mit, ohne dass sich etwas
// verschiebt; ist er aus dem Blick, ist er weg.
export function luftNachScroll({ scrollTop, clientHeight, scrollHeight, luft }) {
  if (luft <= 0) return 0
  const gebraucht = scrollTop + clientHeight - (scrollHeight - luft)
  return Math.max(0, Math.min(luft, Math.ceil(gebraucht)))
}
