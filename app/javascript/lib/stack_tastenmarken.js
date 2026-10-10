// #1916 (Hans): „Die Cards durchnummerieren und durchbuchstabieren: Auf den
// Spines werden entsprechend ihrer Position im Stack fortlaufend die Zahlen
// 1-9 und 0 und dann die Buchstaben q w e r t z u i o p angezeigt … Durch
// Tippen der Taste fokussiert die entsprechende Card."
//
// Die Zuordnung steht hier als reine Funktion (ohne DOM), damit sie ohne
// Build-Schritt prüfbar ist — dieselbe Teilung wie bei stack_restbreite.js.
//
// WARUM NACH POSITION UND NICHT NACH ZEICHEN: `q w e r t z u i o p` ist die
// DEUTSCHE Reihe. Auf einer amerikanischen Tastatur steht an der Stelle des
// `z` ein `y`, eine französische beginnt mit `a z e r t y`. Wer die Taste am
// Zeichen erkennt, trifft dort ins Leere. Der Browser liefert neben dem
// Zeichen auch die physische Lage der Taste (`event.code`: Digit1…Digit0,
// KeyQ…KeyP), und die ist auf jedem Layout dieselbe. Danach horchen wir.
//
// Die ANZEIGE ist der umgekehrte Fall: Dort muss stehen, was auf der Taste
// des Nutzers aufgedruckt ist. Das weiß nur der Browser
// (navigator.keyboard.getLayoutMap, nur Chromium-basierte) — deshalb liefert
// `markeFuerIndex` die deutsche Beschriftung als Rückfall, und die Oberfläche
// ersetzt sie, wenn sie es besser weiß (siehe blade_stack_tastenmarken.js).

// Die Reihenfolge der Plätze: zehn Ziffern wie auf der Tastatur (1…9, dann 0),
// danach die Reihe darunter. Als `code`, also layoutunabhängig.
export const TASTEN_CODES = [
  "Digit1", "Digit2", "Digit3", "Digit4", "Digit5",
  "Digit6", "Digit7", "Digit8", "Digit9", "Digit0",
  "KeyQ", "KeyW", "KeyE", "KeyR", "KeyT",
  "KeyZ", "KeyU", "KeyI", "KeyO", "KeyP"
]

// Die Beschriftung auf einer deutschen Tastatur — Rückfall für die Anzeige.
export const TASTEN_BESCHRIFTUNG = [
  "1", "2", "3", "4", "5", "6", "7", "8", "9", "0",
  "q", "w", "e", "r", "t", "z", "u", "i", "o", "p"
]

// Welche Marke gehört auf den Rücken der Card an Position `index` (0-basiert)?
// Jenseits der Reihe: null — wer mehr als 20 Karten offen hat, bekommt für die
// hinteren keine. Gemessen an 595 Stapel-Ständen betrifft das 2,9 % (Median 3,
// 90-Perzentil 14), und dort navigiert man ohnehin anders.
export function markeFuerIndex(index) {
  if (!Number.isInteger(index) || index < 0) return null
  return TASTEN_BESCHRIFTUNG[index] ?? null
}

// Umgekehrt: Welche Card meint diese Taste? `null`, wenn die Taste nicht zur
// Reihe gehört oder keine Card an der Stelle steht.
//
// `anzahl` begrenzt bewusst: Taste `5` bei drei offenen Karten darf nicht ins
// Leere greifen — sonst stünde der Fokus plötzlich nirgends.
export function indexFuerCode(code, anzahl) {
  const platz = TASTEN_CODES.indexOf(code)
  if (platz < 0) return null
  if (!Number.isInteger(anzahl) || platz >= anzahl) return null
  return platz
}
