// #2493 (Hans): Cards am Rücken (Spine) an eine andere Stelle im Stack ziehen.
// Hier steht die Rechnung, die sich OHNE Browser prüfen lässt; das Ziehen
// selbst liegt in lib/blade_stack_ziehen.js.
//
// Während des Ziehens liegen alle Rücken als schmale Streifen nebeneinander
// in einer Reihe. Der gezogene Rücken sitzt unter dem Mauszeiger — der
// Browser kann den Zeiger nicht versetzen, also kommt die Reihe zum Zeiger
// und nicht umgekehrt.

// Ab so vielen Pixeln Bewegung ist es ein Ziehen und kein Klick mehr.
export const ZIEH_SCHWELLE = 6

export function istZiehen(dx, dy, schwelle = ZIEH_SCHWELLE) {
  return Math.hypot(dx, dy) >= schwelle
}

// Linke Kante der Reihe, so dass die Mitte des Rückens `index` unter dem
// Zeiger liegt — in die Grenzen [grenzeLinks, grenzeRechts] geklemmt, damit
// die Reihe nie aus dem Bild ragt (dann sitzt der Rücken nicht mehr exakt
// unter dem Zeiger; die Zielstelle rechnet trotzdem richtig).
export function reiheLinks(zeigerX, index, breite, anzahl, grenzeLinks, grenzeRechts) {
  const wunsch  = zeigerX - (index * breite + breite / 2)
  const maximum = Math.max(grenzeLinks, grenzeRechts - anzahl * breite)
  return Math.min(Math.max(wunsch, grenzeLinks), maximum)
}

// An welcher Stelle der Reihe der Zeiger steht (0 … anzahl-1).
export function zielIndex(zeigerX, links, breite, anzahl) {
  const i = Math.floor((zeigerX - links) / breite)
  return Math.min(Math.max(i, 0), anzahl - 1)
}

// Die Reihenfolge der ursprünglichen Stellen, wenn die Card von `von` nach
// `nach` wandert: reihenfolge(4, 0, 2) → [1, 2, 0, 3].
export function reihenfolge(anzahl, von, nach) {
  const folge = Array.from({ length: anzahl }, (_, i) => i)
  if (von < 0 || von >= anzahl) return folge
  const ziel = Math.min(Math.max(nach, 0), anzahl - 1)
  folge.splice(von, 1)
  folge.splice(ziel, 0, von)
  return folge
}

// Vor welcher URSPRÜNGLICHEN Stelle die Card nach dem Loslassen einzufügen
// ist — null heißt: ans Ende. Bei unveränderter Stelle ebenfalls null
// (`bewegt` sagt, ob überhaupt etwas zu tun ist).
export function einfuegenVor(anzahl, von, nach) {
  const folge = reihenfolge(anzahl, von, nach)
  const platz = folge.indexOf(von)
  return platz + 1 < folge.length ? folge[platz + 1] : null
}

export function bewegt(von, nach) {
  return von !== nach
}
