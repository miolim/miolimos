// #2846 (aus immoOS #2309; Hans dort): „Wenn ich zu einem Zuletzt-geöffnet-Stack zurückkehre,
// wird nur die Eingangskarte geöffnet, nicht der Stack in dem Zustand, wie ich
// ihn verlassen habe (mit den geöffneten Cards)."
//
// Einen gemerkten Stapel gab es bisher nur für EINSTIEGSLISTEN (`list:…`,
// lib/stack_merkplatz, #1744/#1850): Personenliste, Themen. Ein Eintrag der
// Zuletzt-Listen ist aber eine einzelne Card (`property:7`, `task:5`) — für
// sie wurde nichts gemerkt, und ihre Adresse nennt die Card schon als Stapel
// (`?stack=property:7`), sodass `adresseMitStapel` sie bewusst stehen ließ.
//
// Jetzt merkt sich jeder Stapel, der mit einer einzelnen Card BEGINNT, seinen
// Stand zusätzlich unter dieser Card — unabhängig vom Pfad, denn derselbe
// Stapel entsteht unter /dashboard wie unter /properties. Ein Seitenleisten-
// Eintrag für diese Card schreibt den gemerkten Stand in seine Adresse, aber
// nur, wenn er wirklich mit DIESER Card beginnt.
//
// Ohne Importe (prüfbar mit `node --test`): Die Regel „Reiter gehört nicht zur
// Card" reicht der Aufrufer herein (`ohneReiter`). Im Kern trägt eine Card
// ihren Reiter noch nicht in der Adresse — das kommt mit #1691 (#2847); bis
// dahin ist `ohneReiter` die Identität.

// Die Eingangs-Card eines Stapels — die erste, wenn sie keine Liste ist.
export function einstiegskarte(ids, ohneReiter = (t) => t) {
  const erste = String((ids || [])[0] || "").trim()
  if (!erste || erste.startsWith("list:")) return null
  return ohneReiter(erste) || null
}

export function kartenSchluessel(karte, dauerhaft = false) {
  return `stack.${dauerhaft ? "last." : ""}karte@${karte}`
}

// Merkt den Stapel unter seiner Eingangs-Card (Sitzung + dauerhaft, wie #434).
export function kartenStapelMerken(ids, schreib, ohneReiter = (t) => t) {
  const karte = einstiegskarte(ids, ohneReiter)
  if (!karte || typeof schreib !== "function") return null
  const wert = ids.join(",")
  schreib(kartenSchluessel(karte), wert, "sitzung")
  schreib(kartenSchluessel(karte, true), wert, "dauerhaft")
  return karte
}

// Die Adresse eines Seitenleisten-Eintrags mit dem gemerkten Stapel der Card.
// Unverändert, wenn nichts gemerkt ist oder der Stand mit einer anderen Card
// beginnt.
export function adresseMitKartenStapel(href, karte, lies, ohneReiter = (t) => t) {
  if (!href || !karte || typeof lies !== "function") return href
  let url
  try { url = new URL(href, "http://x") } catch (_) { return href }
  const stand = lies(kartenSchluessel(karte)) || lies(kartenSchluessel(karte, true))
  if (!stand) return href
  if (einstiegskarte(String(stand).split(","), ohneReiter) !== karte) return href
  url.searchParams.set("stack", stand)
  return `${url.pathname}${url.search}${url.hash}`
}
