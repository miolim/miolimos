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
//
// #2153 R2 (Hans): „Es sollte aber dann weiterhin die Möglichkeit geben,
// ältere Antworten in einer Gruppe zusammen einzuklappen … Im Moment ist es
// so, dass das nicht mehr möglich ist, wenn man alle älteren Antworten
// anzeigen lässt. Dann fehlt der Eintrag, um sie wieder einklappen zu
// können." — Richtig, und es war eine Einbahnstraße: Die Kopfzeile verschwand,
// sobald nichts mehr übrig war, und mit ihr der einzige Weg zurück.
//
// Die Kopfzeile trägt deshalb ZWEI Schalter, und sie bleibt stehen, solange
// einer von beiden etwas zu tun hat:
//   zaehlerSichtbar — es gibt noch versteckte Ältere (dann: alle zeigen)
//   einklappenSichtbar — es ist etwas herausgeholt (dann: wieder zusammen)
// Rückgabe zusätzlich: versteckt (je älterer Antwort, älteste zuerst), kopfZahl.
export function sichtbarkeit(anzahl, offen) {
  const a = Math.max(0, Math.trunc(anzahl) || 0)
  const o = Math.min(a, Math.max(0, Math.trunc(offen) || 0))
  const versteckt = []
  for (let i = 0; i < a; i++) versteckt.push(i < a - o)
  const zaehlerSichtbar = a - o > 0
  const einklappenSichtbar = o > 0
  return {
    versteckt,
    kopfZahl: a - o,
    zaehlerSichtbar,
    einklappenSichtbar,
    kopfSichtbar: zaehlerSichtbar || einklappenSichtbar
  }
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

// #2699 (Hans): „Stattdessen soll das über das Chevron passieren mit
// ähnlicher Funktion wie im Bereich Details: Nur die letzte Antwort
// aufgeklappt: Chevron horizontal / Mehr als eine Antwort aufgeklappt:
// Chevron halb unten / Alle Antworten aufgeklappt: Chevron vertikal. Und man
// schaltet immer durch."
//
// Stufe des Chevrons aus dem Stand: "zu" (nichts herausgeholt), "halb"
// (einige herausgeholt, per Nachrücken), "alle".
export function stufe(anzahl, offen) {
  const a = Math.max(0, Math.trunc(anzahl) || 0)
  const o = Math.min(a, Math.max(0, Math.trunc(offen) || 0))
  if (o === 0) return "zu"
  return o < a ? "halb" : "alle"
}

// Was ein Klick auf das Chevron daraus macht: zu → alle, halb → alle,
// alle → zu. „halb" entsteht nur durch Nachrücken (#2153) — ein eigener
// Klick-Schritt dorthin müsste eine willkürliche Zahl herausholen.
export function naechsterOffen(anzahl, offen) {
  const a = Math.max(0, Math.trunc(anzahl) || 0)
  return stufe(a, offen) === "alle" ? 0 : a
}

export const DREHUNG = { zu: "", halb: "rotate(45deg)", alle: "rotate(90deg)" }
