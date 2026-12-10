// #2847 (aus immoOS #1691 übernommen; Hans dort): „Bestünde eine Möglichkeit,
// die Tabs mit in die URL aufzunehmen?" — Ja: Der offene Reiter einer Card
// gehört zu ihrer Adresse.
//
//   <uuid>                     Personen-Card, erster Reiter (oder unbestimmt)
//   <uuid>.communication       dieselbe Card, Reiter „Kommunikation"
//   list:time_entries.task     Zeiten-Liste, Reiter „Nach Aufgabe"
//
// Dieselbe Schreibweise wie bei den Hilfe-Schlüsseln (help:ki.communication)
// — nur dort und bei den Themen-Listen (list:topic:<slug>:<tab>, #350) steht
// der Reiter schon in der Kennung, deshalb werden diese beiden hier nicht
// angefasst. Ebenso Quellen (`src:<slug>`) und Tag-Listen (`list:tag:<name>`):
// Slug bzw. Name dürfen selbst einen Punkt tragen, und Reiter haben sie keine. Die
// DOM-Kennung (data-uuid) bleibt IMMER ohne Reiter; die Endung gibt es nur
// dort, wo ein Stand aufbewahrt wird: Adresse, Sitzung, Verlauf,
// Server-Snapshot.
//
// Zwei Entscheidungen (Hans, im Fork): a) Der ERSTE Reiter steht nicht in der
// Adresse — bestehende Links bleiben wörtlich gleich, und ohne Endung gilt
// weiter das Sitzungsgedächtnis. b) Ein Reiterwechsel ist kein Schritt im
// Card-Verlauf; er schreibt nur den aktuellen Stand fort.
//
// Ohne Importe (prüfbar mit `node --test`). Gegenstück auf dem Server:
// BladeStackLoader.reiter_abtrennen.
const ENDUNG = /^([^.]+)\.([a-z0-9_]+)$/
const EIGENE_FORM = /^(help:|list:topic:|list:tag:|taglist:|src:)/

// Adress-Kennung → { uuid, reiter }. Ohne Endung: reiter = null.
export function zerlege(token) {
  const t = String(token || "")
  if (EIGENE_FORM.test(t)) return { uuid: t, reiter: null }
  const m = t.match(ENDUNG)
  return m ? { uuid: m[1], reiter: m[2] } : { uuid: t, reiter: null }
}

export function uuidVon(token) {
  return zerlege(token).uuid
}

// Adress-Kennung aus DOM-Kennung + Reiter. Der erste Reiter bleibt weg (a).
export function tokenFuer(uuid, reiter, ersterReiter) {
  if (!reiter || reiter === ersterReiter || EIGENE_FORM.test(uuid)) return uuid
  return `${uuid}.${reiter}`
}

// Die äußerste Reiterleiste einer Card (wie beim Fragezeichen, lib/help_tab):
// offener Reiter und erster Reiter — oder null, wenn die Card keine hat.
export function reiterDerCard(card) {
  const leiste = card?.querySelector?.('[data-controller~="simple-tabs"]')
  if (!leiste) return null
  const tabs = [...(leiste.querySelectorAll?.('[data-simple-tabs-target="tab"]') || [])]
  const panel = leiste.querySelector?.(':scope > [data-simple-tabs-target="panel"]:not(.hidden)')
  const offen = panel?.dataset?.name || null
  const erster = tabs[0]?.dataset?.name || null
  return { offen, erster, leiste }
}

export function tokenDerCard(card) {
  const uuid = card?.dataset?.uuid || ""
  const r = reiterDerCard(card)
  return r ? tokenFuer(uuid, r.offen, r.erster) : uuid
}

// Welcher Reiter steht in der Adresse für diese Card? null = keiner genannt.
export function reiterAusAdresse(uuid, stackParam) {
  for (const token of String(stackParam || "").split(",")) {
    const z = zerlege(token.trim())
    if (z.uuid === uuid) return z.reiter
  }
  return null
}
