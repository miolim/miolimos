// #1851 (Hans): „Es soll möglich sein, Cards so zu öffnen, dass sie die ganze
// Fenster-Breite nutzen." Erster Schritt ist der Knopf an der Card — er rechnet
// einmal aus, was im Stapel gerade frei ist, und setzt das als Breite.
//
// Die Rechnung steht hier als reine Funktion (ohne DOM), damit sie ohne
// Build-Schritt prüfbar ist — dieselbe Teilung wie bei blade_stack_close.js
// und stack_merkplatz.js.
//
// Die Regel, die Hans beschrieben hat:
//   • Die Card nimmt den Platz, den die anderen übrig lassen.
//   • Steht rechts noch etwas, hängt sie am Rücken der ersten folgenden Card —
//     die folgenden stehen also so weit rechts außen wie möglich.
//   • Unter die Standardbreite geht es nicht: Ist weniger Platz da, behält sie
//     diese. Dann scrollt der Stapel wie bisher.

// Absolute Untergrenze — darunter ist eine Card kein Inhalt mehr, sondern ein
// Streifen. Entspricht der Grenze, die der Zieh-Griff schon zieht.
export const MIN_BREITE = 280

// breiten:   Breiten ALLER offenen Cards in Pixel, in Stapelreihenfolge
// index:     welche davon ausgedehnt werden soll
// container: nutzbare Breite des Stapels in Pixel
// standard:  Standardbreite dieser Kartenart (Untergrenze, s.o.)
export function restbreite({ breiten, index, container, standard }) {
  if (!Array.isArray(breiten) || index < 0 || index >= breiten.length) return null
  if (!(container > 0)) return null

  const andere = breiten.reduce((summe, b, i) => (i === index ? summe : summe + b), 0)
  const frei = container - andere

  // Untergrenze: die Standardbreite dieser Kartenart, aber nie unter MIN_BREITE
  // (eine Kartenart ohne gepflegte Breite hätte sonst gar keinen Boden).
  const boden = Math.max(MIN_BREITE, Math.round(standard) || 0)
  return Math.max(boden, Math.round(frei))
}

// Lohnt sich der Knopf überhaupt? Ist die Card schon so breit wie der freie
// Platz, soll der Klick nichts tun — sonst wackelt das Layout ohne Wirkung.
export function lohntSich({ breiten, index, container, standard }) {
  const ziel = restbreite({ breiten, index, container, standard })
  if (ziel === null) return false
  return Math.abs(ziel - breiten[index]) > 1
}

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
// eintraege: [{ fest: <px>|null, boden: <px> }] in Stapelreihenfolge.
//            `fest` = Breite einer gewöhnlichen Card; null = elastisch.
// Rückgabe:  Array der Zielbreiten (null, wo nichts zu setzen ist).
export function verteileFreienPlatz({ eintraege, container }) {
  const elastisch = eintraege.filter(e => e.fest == null)
  if (elastisch.length === 0) return eintraege.map(() => null)

  const festeSumme = eintraege.reduce((s, e) => s + (e.fest ?? 0), 0)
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
