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

// #1851 R2 (Hans): „Ich kann die rechten Cards nicht nach rechts auf die
// Spines zusammenscrollen lassen, so dass die Card wieder volle Breite hat."
// Cards RECHTS hängen am Rand und belegen nur ihren Rücken — vorher wurden
// sie mit voller Breite abgezogen, und die Card fiel auf ihre Standardbreite.
test("Cards RECHTS zaehlen nur mit ihrem Ruecken", () => {
  // Hans' Stapel: Themenliste (elastisch) + zwei Wissens-Cards à 736
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: null, boden: 672 }, { fest: 736, boden: 0 }, { fest: 736, boden: 0 } ],
    container: 1662
  })
  assert.deepEqual(ziele, [ 1606, null, null ], "1662 minus zweimal Rücken (28)")
})

test("links voll, rechts nur Ruecken — gemischt", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 400, boden: 0 }, { fest: null, boden: 300 }, { fest: 700, boden: 0 } ],
    container: 1600
  })
  assert.deepEqual(ziele, [ null, 1172, null ], "1600 - 400 (links voll) - 28 (rechts Rücken)")
})

test("der Ruecken-Platz laesst sich einstellen", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: null, boden: 300 }, { fest: 700, boden: 0 } ],
    container: 1000, spine: 40
  })
  assert.deepEqual(ziele, [ 960, null ])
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
