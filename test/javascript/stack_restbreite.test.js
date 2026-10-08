// #1851 (Hans): „Cards auf ganzer (Rest-)Breite öffnen." Kartenarten mit dem
// Häkchen nehmen den Platz, den die anderen übrig lassen — Cards links zählen
// voll, Cards rechts nur mit ihrem Rücken. Die Rechnung steht als reine
// Funktion, hier geprüft ohne DOM.
import { test } from "node:test"
import assert from "node:assert/strict"
import { verteileFreienPlatz, MIN_BREITE } from "../../app/javascript/lib/stack_restbreite.js"


test("eine elastische Card bekommt, was die Cards LINKS uebrig lassen", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 672, boden: 0 }, { fest: null, boden: 576 } ],
    container: 1942
  })
  assert.deepEqual(ziele, [ null, 1270 ])
})

// #1851 R3 (Hans' Fall): „die rechten Cards nach rechts auf die Spines
// zusammenscrollen lassen, so dass die Card wieder volle Breite hat."
//
// Der Weg dahin ist das EINKLAPPEN: Eine eingeklappte Card misst 28 px
// (Rückenbreite) und gibt ihren Platz damit frei. Hans' Stapel, 1994 px
// nutzbar, Themenliste elastisch (Standardbreite 672), zwei Wissens-Cards
// à 736.
test("eingeklappte Cards geben ihren Platz frei", () => {
  const stapel = (b1, b2) => verteileFreienPlatz({
    eintraege: [ { fest: null, boden: 672 }, { fest: b1, boden: 0 }, { fest: b2, boden: 0 } ],
    container: 1994
  })[0]

  assert.equal(stapel(736, 736), 672, "beide offen: der Platz reicht nicht, es gilt die Standardbreite")
  assert.equal(stapel(28, 736), 1230, "eine eingeklappt")
  assert.equal(stapel(28, 28), 1938, "beide eingeklappt — die Card nutzt fast den ganzen Schirm")
})

test("zwei elastische Cards teilen sich den Platz", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 400, boden: 0 }, { fest: null, boden: 300 }, { fest: null, boden: 300 } ],
    container: 1600
  })
  // 1600 - 400 = 1200 frei, Böden 600, Überschuss 600 → je 300 dazu
  assert.deepEqual(ziele, [ null, 600, 600 ])
})

test("ein ungerader Rest geht an die erste", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: null, boden: 300 }, { fest: null, boden: 300 } ],
    container: 901
  })
  assert.deepEqual(ziele, [ 451, 450 ])
})

// Hans: „wenn weniger Platz als für die Standardbreite vorhanden ist, behält
// sie die Standardbreite."
test("reicht der Platz nicht, bekommt jede ihre Untergrenze", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 960, boden: 0 }, { fest: 576, boden: 0 }, { fest: null, boden: 576 } ],
    container: 1280
  })
  assert.deepEqual(ziele, [ null, null, 576 ], "faellt auf die Standardbreite, der Stapel scrollt")
})

// Der Fallstrick, der das Layout aufschaukeln würde: Ginge die elastische Card
// mit ihrer AKTUELLEN Breite in die Rechnung, käme bei jedem Lauf etwas drauf.
test("mehrfaches Rechnen aendert das Ergebnis nicht", () => {
  const argumente = {
    eintraege: [ { fest: 672, boden: 0 }, { fest: null, boden: 576 } ],
    container: 1942
  }
  const erst = verteileFreienPlatz(argumente)
  const nochmal = verteileFreienPlatz(argumente)
  assert.deepEqual(erst, nochmal)
  assert.deepEqual(erst, [ null, 1270 ])
})

test("ohne elastische Card bleibt alles, wie es ist", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 672, boden: 0 }, { fest: 576, boden: 0 } ],
    container: 1942
  })
  assert.deepEqual(ziele, [ null, null ])
})

test("ohne gepflegte Standardbreite greift auch hier die Untergrenze", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 1800, boden: 0 }, { fest: null, boden: 0 } ],
    container: 1920
  })
  assert.deepEqual(ziele, [ null, MIN_BREITE ])
})

// #1851 R4 (Hans): „Können wir es … zumindest für die Tastatur und das
// Mousewheel machen? Das sind ja diskrete Positionen, die sich vorhersagen
// lassen." — Der diskrete Zustand ist der Fokus.
const mitFokus = (fest, boden, aktiv) => ({ fest, boden, aktiv })

test("hat die elastische Card den Fokus, zaehlen die anderen als Ruecken", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ mitFokus(null, 672, true), mitFokus(736, 0, false), mitFokus(736, 0, false) ],
    container: 1790
  })
  assert.deepEqual(ziele, [ 1734, null, null ], "1790 minus zweimal Rücken")
})

// #1851 R5 (Hans): „Stattdessen sollte zuerst nur die Card … aufgeklappt
// werden." Der Fokus wandert nach rechts, und die Cards dahinter bleiben als
// Rücken stehen — eine Stufe je Geste statt einem Sprung auf die
// Standardbreite. Hans' Stapel, 1994 px nutzbar.
test("der Fokus wandert nach rechts und klappt die Cards eine nach der anderen auf", () => {
  const stufe = (fokusIdx) => verteileFreienPlatz({
    eintraege: [ 0, 1, 2 ].map(i => mitFokus(i === 0 ? null : 736, i === 0 ? 672 : 0, i === fokusIdx)),
    container: 1994
  })[0]

  assert.equal(stufe(0), 1938, "Fokus auf der Themenliste: beide rechts sind Rücken")
  assert.equal(stufe(1), 1230, "Fokus auf der ersten Wissens-Card: nur sie klappt auf")
  assert.equal(stufe(2), 672,  "Fokus auf der zweiten: beide offen, es gilt die Standardbreite")
})

// Die ersten zwei Stufen müssen in den Container PASSEN — sonst scrollt der
// Stapel, und beim Scrollen verdeckt die nächste Card die elastische (das war
// der Fehler in R2).
test("bis der Platz nicht mehr reicht, passt der Stapel genau ins Fenster", () => {
  const summe = (fokusIdx) => {
    const eintraege = [ 0, 1, 2 ].map(i => mitFokus(i === 0 ? null : 736, i === 0 ? 672 : 0, i === fokusIdx))
    const ziele = verteileFreienPlatz({ eintraege, container: 1994 })
    // Was im Fenster steht: die elastische in Zielbreite, die fokussierte und
    // alles links davon voll, der Rest als Rücken.
    return eintraege.reduce((s, e, i) => s + (e.fest == null ? ziele[i] : (i > fokusIdx ? 28 : e.fest)), 0)
  }
  assert.equal(summe(0), 1994)
  assert.equal(summe(1), 1994)
})

test("eine Card LINKS der fokussierten zaehlt voll, auch als Ruecken-Kandidat", () => {
  // Reihenfolge: feste Card, elastische, feste. Fokus auf der elastischen.
  const ziele = verteileFreienPlatz({
    eintraege: [ mitFokus(400, 0, false), mitFokus(null, 300, true), mitFokus(736, 0, false) ],
    container: 1600
  })
  assert.deepEqual(ziele, [ null, 1172, null ], "1600 - 400 (links, voll) - 28 (rechts, Rücken)")
})

// Ohne diese Eigenschaft liefe die Rechnung im Kreis: Breite ändern → Layout
// ändern → Breite ändern. Der Fokus ändert sich durch die Breite NICHT.
test("zweimal rechnen ergibt dasselbe — auch mit Fokus", () => {
  const argumente = {
    eintraege: [ mitFokus(null, 672, true), mitFokus(736, 0, false) ],
    container: 1790
  }
  assert.deepEqual(verteileFreienPlatz(argumente), verteileFreienPlatz(argumente))
})

test("ohne Fokus-Angabe bleibt es bei der alten Rechnung", () => {
  // Rückwärtskompatibel: ältere Aufrufer kennen `aktiv` nicht.
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: null, boden: 672 }, { fest: 736, boden: 0 } ],
    container: 1790
  })
  assert.deepEqual(ziele, [ 1054, null ], "1790 - 736")
})
