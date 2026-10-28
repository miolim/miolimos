// #2153 (Hans): „Wenn man die Antworten eingeklappt hat und die vorletzte
// ausklappt, wird die drittletzte aus der eingeklappten Gruppe herausgeholt
// und eingeklappt angezeigt, so dass man sie mit einem Klick ausklappen kann."
//
// Die reine Rechnung dazu, ohne DOM — damit sie als node-Test prüfbar ist.
//
// Begriffe:
//   anzahl — wie viele ältere Antworten es gibt (die hinter der Kopfzeile).
//            Sie stehen im DOM in chronologischer Folge, die ÄLTESTE zuerst.
//   offen  — wie viele davon schon herausgeholt sind. Gezählt wird vom
//            JÜNGSTEN Ende her: offen = 1 heißt, die jüngste der älteren ist
//            sichtbar (eingeklappt), alle davor noch weg.

// Welche der älteren Antworten sind versteckt, und was steht in der Kopfzeile?
// Rückgabe: { versteckt: [bool je älterer Antwort, älteste zuerst],
//             kopfZahl, kopfSichtbar }
export function sichtbarkeit(anzahl, offen) {
  const a = Math.max(0, Math.trunc(anzahl) || 0)
  const o = Math.min(a, Math.max(0, Math.trunc(offen) || 0))
  const versteckt = []
  for (let i = 0; i < a; i++) versteckt.push(i < a - o)
  return { versteckt, kopfZahl: a - o, kopfSichtbar: a - o > 0 }
}

// Wie viele sind nach einem Klick offen? Nachgerückt wird GENAU DANN, wenn die
// Antwort, die gerade aufgeklappt wurde, die älteste sichtbare war — denn dann
// ist oben wieder Platz für eine Vorschau. Klappt man sie wieder zu, rückt
// nichts zurück: Einmal Herausgeholtes bleibt da, sonst springt die Liste
// unter dem Finger weg.
export function nachGeruecktZahl(anzahl, offen, { aeltesteSichtbar, jetztOffen }) {
  const a = Math.max(0, Math.trunc(anzahl) || 0)
  const o = Math.min(a, Math.max(0, Math.trunc(offen) || 0))
  if (!aeltesteSichtbar || !jetztOffen) return o
  return Math.min(a, o + 1)
}

// Aus dem Speicher gelesene Werte sind Text und können Unsinn enthalten
// (fremde Hand, alter Stand, anderes Thema). Eine Zahl, die nicht in den
// Bereich passt, ist wie kein Wert: Dann gilt die Vorgabe 0.
export function gelesen(wert, anzahl) {
  const n = Number.parseInt(wert, 10)
  if (!Number.isFinite(n) || n < 0) return 0
  return Math.min(n, Math.max(0, Math.trunc(anzahl) || 0))
}
