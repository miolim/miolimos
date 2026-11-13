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

// #2325 R2 (Hans: „Ab der dritten Fadenebene kleben nur noch die innersten
// zwei" — „Guter Vorschlag!"). Jede Zeile hat eine Fadenebene: -1 für Titel
// und Antworten-Zeilen (kleben immer), 0 für das Hauptgespräch, 1 für einen
// Nebenfaden usw. Steckt man in Ebene D ≥ 2, fallen alle Zeilen mit Ebene
// < D-1 aus dem Stapel.
//
// „Steckt in D" heißt: Eine Zeile der Ebene D klebt in DER Anordnung, in der
// die äußeren schon weg sind. So gemessen kippt der Stapel nicht hin und her:
// Ist D gewählt, klebt die Zeile dort auch; scrollt man zurück, bis sie
// nicht mehr klebt, gilt die nächstflachere Ebene, und dort klebt die Zeile
// (weiter unten) ebenfalls.
//
// zeilen: [{ ebene, hoehe, natuerlich, ende }] in Dokument-Reihenfolge;
// natuerlich = wo die Zeile ohne Kleben stünde, ende = Unterkante ihres
// Klebe-Bereichs, beides im selben Maß wie die top-Werte. Liefert
// { tiefe, drin: [bool], oben: [px | null] }.
export function stapelWaehlen(zeilen, umfasst, basis = 0) {
  const n = zeilen.length
  const tiefste = zeilen.reduce((m, z) => Math.max(m, z.ebene), -1)
  const anordnung = (tiefe) => {
    const drin = zeilen.map(z => z.ebene < 0 || tiefe < 2 || z.ebene >= tiefe - 1)
    const idx = []
    drin.forEach((d, i) => { if (d) idx.push(i) })
    const teil = stapelOben(idx.length, k => zeilen[idx[k]].hoehe, (a, b) => umfasst(idx[a], idx[b]), basis)
    const oben = new Array(n).fill(null)
    idx.forEach((i, k) => { oben[i] = teil[k] })
    return { tiefe, drin, oben }
  }
  for (let d = tiefste; d >= 2; d--) {
    const a = anordnung(d)
    const steckt = zeilen.some((z, i) =>
      z.ebene === d && z.natuerlich <= a.oben[i] + 0.5 && z.ende > a.oben[i] + z.hoehe)
    if (steckt) return a
  }
  return anordnung(0)
}
