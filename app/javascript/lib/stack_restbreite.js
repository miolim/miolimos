// #1851 (Hans): „Es soll möglich sein, Cards so zu öffnen, dass sie die ganze
// Fenster-Breite nutzen."
//
// Die Rechnung steht hier als reine Funktion (ohne DOM), damit sie ohne
// Build-Schritt prüfbar ist — dieselbe Teilung wie bei blade_stack_close.js
// und stack_merkplatz.js.
//
// Die Regel, die Hans beschrieben hat:
//   • Die Card nimmt den Platz, den die anderen übrig lassen.
//   • Cards RECHTS hängen am rechten Rand und belegen nur ihren Rücken — „so
//     dass die Fenster-Breite-Card den maximalen Platz nutzen kann".
//   • Unter die Standardbreite geht es nicht: Ist weniger Platz da, behält sie
//     diese. Dann scrollt der Stapel wie bisher.

// Absolute Untergrenze — darunter ist eine Card kein Inhalt mehr, sondern ein
// Streifen. Entspricht der Grenze, die der Zieh-Griff schon zieht.
export const MIN_BREITE = 280

// #1851 Stufe 2: Die Einstellung je Kartenart. Vor jedem Neu-Layout bekommen
// die elastischen Cards den Platz, den die festen übrig lassen.
//
// Zwei Dinge sind wichtig, damit das stabil bleibt:
//   • Elastische Cards gehen mit ihrer UNTERGRENZE in die Rechnung ein, nicht
//     mit ihrer aktuellen Breite — sonst wüchse eine Card bei jedem Lauf um
//     den eigenen Zuwachs weiter.
//   • Bleibt nichts übrig, bekommt jede ihre Untergrenze; der Stapel scrollt
//     dann wie bisher (Hans: „wenn weniger Platz als für die Standardbreite
//     vorhanden ist, behält sie die Standardbreite").
//
// #1851 R2 (Hans): „Ich kann die rechten Cards nicht nach rechts auf die
// Spines zusammenscrollen lassen, so dass die Card wieder volle Breite hat."
//
// Der Fehler lag in der Rechnung: Cards RECHTS der elastischen wurden mit
// ihrer vollen Breite abgezogen. Dabei sagt die Aufgabe ausdrücklich, dass sie
// „am rechten Bildschirmrand hängen, so dass die Fenster-Breite-Card den
// maximalen Platz nutzen kann" — sie belegen also nur ihren Rücken-Platz, und
// der Rest des Stapels wird scrollbar. Cards LINKS stehen dagegen wirklich im
// Weg und zählen voll.
//
// eintraege: [{ fest: <px>|null, boden: <px> }] in Stapelreihenfolge.
//            `fest` = Breite einer gewöhnlichen Card; null = elastisch.
// spine:     Platz, den eine Card rechts der elastischen behält (Rückenbreite).
// Rückgabe:  Array der Zielbreiten (null, wo nichts zu setzen ist).
export function verteileFreienPlatz({ eintraege, container, spine = 28 }) {
  const elastisch = eintraege.filter(e => e.fest == null)
  if (elastisch.length === 0) return eintraege.map(() => null)

  const letzteElastische = eintraege.map(e => e.fest).lastIndexOf(null)
  const festeSumme = eintraege.reduce((summe, e, i) => {
    if (e.fest == null) return summe
    return summe + (i > letzteElastische ? spine : e.fest)
  }, 0)
  const boeden     = elastisch.reduce((s, e) => s + bodenVon(e), 0)
  const frei       = (container || 0) - festeSumme

  // Reicht es nicht einmal für die Untergrenzen: jede bekommt ihre eigene.
  if (frei <= boeden) return eintraege.map(e => (e.fest == null ? bodenVon(e) : null))

  // Sonst den Überschuss gleichmäßig verteilen (Rest auf die erste).
  const ueberschuss = frei - boeden
  const jeCard      = Math.floor(ueberschuss / elastisch.length)
  let rest          = ueberschuss - jeCard * elastisch.length
  return eintraege.map(e => {
    if (e.fest != null) return null
    const extra = rest > 0 ? (rest--, 1) : 0
    return bodenVon(e) + jeCard + extra
  })
}

function bodenVon(eintrag) {
  return Math.max(MIN_BREITE, Math.round(eintrag.boden) || 0)
}
