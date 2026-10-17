// #1853 Punkt 2 (Hans): „ein weiterer Toggle-Button, der zwischen ‚Alle' und
// ‚Stack' umschaltet. Mit Stack sieht man nur die Aufgaben, die im Stack sind."
//
// Die Entscheidung je Zeile steht hier als reine Funktion — der
// list-search-Controller liefert nur DOM und Zustand. Zwei Regeln greifen
// zusammen (Suchbegriff und Stapel-Modus), und genau an so einer Stelle will
// man prüfen können, ohne einen Browser zu starten.
//
// `offene === null` heißt: kein Stapel in Sicht (die Liste steht allein auf
// einer Seite). Dann blendet der Modus nichts aus — eine leere Liste wäre
// hier nur verwirrend, nicht richtig. `kennung === null` heißt: Diese Zeile
// gehört zu keiner Card; sie ist vom Modus nicht betroffen.
export function zeileSichtbar({ text = "", kennung = null } = {},
                              { q = "", nurStapel = false, offene = null } = {}) {
  if (q && !String(text).toLowerCase().includes(q)) return false
  if (!nurStapel) return true
  if (offene === null) return true
  if (!kennung) return true
  return offene.has(kennung)
}
