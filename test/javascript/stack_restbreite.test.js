// #1851 (Hans): „Cards auf ganzer (Rest-)Breite öffnen." Erster Schritt ist
// der Knopf an der Card — er rechnet einmal aus, was im Stapel gerade frei
// ist. Die Rechnung steht als reine Funktion, hier geprüft ohne DOM.
import { test } from "node:test"
import assert from "node:assert/strict"
import { restbreite, lohntSich, verteileFreienPlatz, MIN_BREITE } from "../../app/javascript/lib/stack_restbreite.js"

// Ein typischer Stapel: Liste (960) + zwei Cards (576) in einem 1920er Fenster.
const STAPEL = { breiten: [ 960, 576, 576 ], container: 1920, standard: 576 }

test("die Card nimmt, was die anderen uebrig lassen", () => {
  // 1920 - 960 - 576 = 384 … aber unter der Standardbreite, also 576.
  assert.equal(restbreite({ ...STAPEL, index: 2 }), 576)
  // Breiteres Fenster: 2560 - 960 - 576 = 1024.
  assert.equal(restbreite({ ...STAPEL, container: 2560, index: 2 }), 1024)
})

test("auch eine Card MITTEN im Stapel bekommt den freien Platz", () => {
  assert.equal(restbreite({ ...STAPEL, container: 2560, index: 1 }), 2560 - 960 - 576)
})

test("die einzige Card im Stapel bekommt das ganze Fenster", () => {
  assert.equal(restbreite({ breiten: [ 576 ], index: 0, container: 1920, standard: 576 }), 1920)
})

// Hans: „Neben der Mindestbreite gibt es noch eine Standardbreite, die nicht
// unterschritten wird."
test("die Standardbreite ist der Boden — darunter geht es nicht", () => {
  // Enges Fenster, viele Cards: rechnerisch bliebe fast nichts.
  const eng = { breiten: [ 960, 576, 576, 576 ], index: 3, container: 1280, standard: 576 }
  assert.equal(restbreite(eng), 576, "faellt auf die Standardbreite zurueck")
})

test("ohne gepflegte Standardbreite greift die absolute Untergrenze", () => {
  const ohne = { breiten: [ 1800, 576 ], index: 1, container: 1920, standard: 0 }
  assert.equal(restbreite(ohne), MIN_BREITE)
})

test("unsinnige Eingaben ergeben nichts, statt etwas Falsches", () => {
  assert.equal(restbreite({ breiten: [ 576 ], index: 5, container: 1920, standard: 576 }), null)
  assert.equal(restbreite({ breiten: [ 576 ], index: -1, container: 1920, standard: 576 }), null)
  assert.equal(restbreite({ breiten: [ 576 ], index: 0, container: 0, standard: 576 }), null)
  assert.equal(restbreite({ breiten: null, index: 0, container: 1920, standard: 576 }), null)
})

// Ohne diese Prüfung würde der Knopf das Layout neu rechnen, ohne etwas zu
// ändern — die Card zuckt, und nichts passiert.
test("der Knopf lohnt nur, wenn sich die Breite wirklich aendert", () => {
  const breit = { breiten: [ 960, 960 ], index: 1, container: 1920, standard: 576 }
  assert.equal(restbreite(breit), 960, "Vorbedingung: sie ist schon genau so breit")
  assert.equal(lohntSich(breit), false)

  assert.equal(lohntSich({ ...STAPEL, container: 2560, index: 2 }), true)
})

test("ein Pixel Abweichung gilt noch nicht als Aenderung (Rundung)", () => {
  const fast = { breiten: [ 960, 959 ], index: 1, container: 1920, standard: 576 }
  assert.equal(lohntSich(fast), false)
})

// ── Stufe 2: die Einstellung je Kartenart ────────────────────────────────

test("eine elastische Card bekommt, was die festen uebrig lassen", () => {
  const ziele = verteileFreienPlatz({
    eintraege: [ { fest: 672, boden: 0 }, { fest: null, boden: 576 } ],
    container: 1942
  })
  assert.deepEqual(ziele, [ null, 1270 ])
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
