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
// #1851 R3: Jede Card zählt mit ihrer TATSÄCHLICHEN Breite — eine eingeklappte
// also mit ihren 28 px (Rückenbreite). Damit gibt das Einklappen einer Card
// den Platz frei, und genau das ist der Weg zu „die Card nutzt den maximalen
// Platz": rechte Cards einklappen, die elastische wächst.
//
// R2 hatte versucht, Cards RECHTS pauschal nur mit ihrem Rücken zu zählen.
// Das machte die elastische Card zwar sofort breit, ließ den Stapel aber immer
// scrollen — und beim Scrollen schob sich die nächste Card über sie, statt sie
// freizugeben (Hans' Messung: Card 1938 breit, ab 1231 verdeckt).
//
// Die Breite vom Scrollstand abhängig zu machen, geht nicht: Die nächste Card
// liegt direkt hinter der elastischen im Fluss. Schrumpft diese, rückt jene
// nach links und verdeckt sie erneut — die Rechnung läuft gegen null, statt
// sich einzupendeln.
//
// #1851 R4 (Hans): „Können wir es dann nicht für das freie Scrollen, aber
// zumindest für die Tastatur und das Mousewheel machen? Das sind ja diskrete
// Positionen, die sich vorhersagen lassen."
//
// Ja — und der diskrete Zustand ist der FOKUS. Er ändert sich nicht durch die
// Breite, anders als der Scrollstand, der im Kreis lief.
//
// #1851 R5 (Hans, zum Rückweg): „Stattdessen sollte zuerst nur die Card …
// aufgeklappt werden." Damit steht die Regel allgemein — und einfacher als in
// R4, wo nur der Fokus auf der elastischen Card einen Sonderfall bildete:
//
//   Cards RECHTS der fokussierten zählen nur mit ihrem Rücken.
//   Die fokussierte selbst und alles links von ihr zählt voll.
//
// Das sind genau die Stufen, die Hans beschrieben hat (sein Stapel, 1994 px,
// Themenliste elastisch mit Standardbreite 672, zwei Wissens-Cards à 736):
//
//   Fokus Themenliste   → 1994 − 28 − 28  = 1938   beide rechts als Rücken
//   Fokus Wissens-Card 1→ 1994 − 736 − 28 = 1230   nur die erste klappt auf
//   Fokus Wissens-Card 2→ 1994 − 736 − 736 = 522 → 672 (Standardbreite)
//
// Die ersten zwei Stufen passen damit exakt in den Container: nichts verdeckt
// etwas, nichts muss gescrollt werden. Das ist der Unterschied zu R2, das
// Cards rechts der ELASTISCHEN pauschal als Rücken zählte — dort blieb der
// Stapel immer breiter als das Fenster, und beim Scrollen schob sich die
// nächste Card über die elastische.
//
// eintraege: [{ fest: <px>|null, boden: <px>, aktiv: <bool> }] in Stapelreihenfolge.
//            `fest` = tatsächliche Breite einer gewöhnlichen Card
//            (eingeklappt: die Rückenbreite); null = elastisch.
// spine:     Platz, den eine Card rechts der fokussierten behält.
// Rückgabe:  Array der Zielbreiten (null, wo nichts zu setzen ist).
export function verteileFreienPlatz({ eintraege, container, spine = 28 }) {
  const elastisch = eintraege.filter(e => e.fest == null)
  if (elastisch.length === 0) return eintraege.map(() => null)

  // Ohne Fokus-Angabe (ältere Aufrufer) zählt jede Card voll — dann ist
  // `fokus` = -1 und keine Card liegt rechts davon.
  const fokus = eintraege.findIndex(e => e.aktiv)

  // #1858 (Hans): „Hier wird die rechte Card, die jetzt Fensterbreite-
  // Einstellung hat, nicht über das ganze Fenster ausgedehnt."
  //
  // Sein Stapel hatte DREI elastische Cards (seit `ki` dazukam). Dann gab es
  // keine feste Card mehr, die als Rücken hätte wegklappen können: Die
  // Summe der Standardbreiten (672+736+736) überstieg das Fenster, also
  // bekam jede nur ihre eigene — die fokussierte blieb bei 736.
  //
  // Die Regel dafür ist einfacher als die Stufen unten, und sie ist das,
  // was „volle Breite" eigentlich heißt: **Die Card, auf die man schaut,
  // nutzt das Fenster.** Alle anderen weichen auf ihre Standardbreite und
  // kleben als Rücken am Rand — links wie rechts. Links ist das sogar
  // stabiler als rechts: Eine Card links klebt per `left: i*step` und
  // belegt dort genau ihren Rücken, ganz unabhängig davon, wie breit die
  // fokussierte Card wird.
  //
  // Für den Fall „eine elastische Card, feste rechts" (R4/R5) kommt dabei
  // dasselbe heraus wie vorher — die Stufen aus R5 bleiben also, solange
  // der Fokus auf einer FESTEN Card liegt.
  const fokusEintrag = fokus >= 0 ? eintraege[fokus] : null
  if (fokusEintrag && fokusEintrag.fest == null) {
    const ruecken = (eintraege.length - 1) * spine
    const ziel    = Math.max(bodenVon(fokusEintrag), (container || 0) - ruecken)
    return eintraege.map((e, i) => {
      if (e.fest != null) return null
      return i === fokus ? ziel : bodenVon(e)
    })
  }
  const festeSumme = eintraege.reduce((summe, e, i) => {
    if (e.fest == null) return summe
    const rechtsVomFokus = fokus >= 0 && i > fokus
    return summe + (rechtsVomFokus ? Math.min(e.fest, spine) : e.fest)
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
