// #2847 (aus immoOS #1722 übernommen): angeheftete Hilfe — der Zustand und
// die reine Entscheidung, ohne DOM-Seiteneffekte (testbar mit node --test).
//
// Hans (im Fork): „Mit aktiviertem Icon wird die Hilfecard immer rechts als letzte Card
// angezeigt und zeigt immer die Hilfe zu dieser letzten Inhaltscard an."
// a) Der Zustand gilt nur in diesem Browser-Tab (sessionStorage).

const SCHLUESSEL = "hilfe-angeheftet"

export function hilfeAngeheftet(speicher = globalThis.sessionStorage) {
  try { return speicher?.getItem(SCHLUESSEL) === "1" } catch { return false }
}

export function hilfeAnheften(an, speicher = globalThis.sessionStorage) {
  try {
    if (an) speicher?.setItem(SCHLUESSEL, "1")
    else speicher?.removeItem(SCHLUESSEL)
  } catch { /* privater Modus: dann eben nicht */ }
}

// Die Hilfe-Art einer Card aus ihrer Stack-Kennung — dieselbe Regel wie
// HilfeHelper#hilfe_schluessel auf dem Server, nur als Rückfall für Cards
// ohne Fragezeichen im Rücken.
export function hilfeArtAusKennung(stackId) {
  const id = String(stackId || "")
  if (/^list:[^:]+$/.test(id)) return id
  const seite = id.match(/^(settings|settingssub):([a-z0-9_]+)/)
  if (seite) return `${seite[1]}:${seite[2]}`
  const art = id.split(":")[0]
  if (/^[0-9a-f]{8}-[0-9a-f]{4}-/.test(art)) return "ki"
  return art || null
}

// Welche Hilfe soll die angeheftete Card zeigen? `basis` = Art vom Fragezeichen
// (oder aus der Kennung), `reiter` = offener Reiter der letzten Inhalts-Card.
// Liefert die Stack-Kennung der Hilfe, oder null, wenn sie schon stimmt.
export function angehefteteHilfeZiel(basis, reiter, aktuell) {
  const art = String(basis || "").replace(/^help:/, "").split(".")[0]
  if (!art) return null
  const ziel = `help:${reiter ? `${art}.${reiter}` : art}`
  return ziel === aktuell ? null : ziel
}
