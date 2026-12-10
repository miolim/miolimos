// #1850 (aus immoOS #1744, Hans): „Wenn ich die Personenliste öffne und einige
// Personencards aufrufe, wird dieser Stack nicht erinnert."
//
// Zwei Ursachen: Der Sidebar-Eintrag öffnet `?stack=list:persons` — eine
// Adresse MIT Stapel gewann immer, der gemerkte Stand kam nie zurück. Und
// „Wissen" und „Personen" liegen beide unter /knowledge_items, teilten sich
// also EINEN Merkplatz.
//
// Deshalb merkt sich jede Einstiegsliste ihren eigenen Stapel. Die reine
// Schlüssel- und Zuordnungslogik steht hier (ohne DOM, ohne Storage), damit
// sie ohne Build-Schritt prüfbar ist — dieselbe Teilung wie bei
// blade_stack_close.js. Die Speicherzugriffe bleiben im Mixin.

// Die Einstiegsliste eines Stapels: die erste Card, wenn sie eine Liste ist.
export function einstiegsliste(ids) {
  const erste = String((ids || [])[0] || "")
  return erste.startsWith("list:") ? erste : null
}

// Merkplatz-Schlüssel. Ohne Liste der alte Schlüssel je Pfad — er bleibt als
// Rückfall für ältere Stände und für Stapel ohne Liste vorn.
// #1927 (Hans): „definierend ist nur die Card, nicht der Reiter. Der Stack
// ändert sich ja auch nicht, wenn ich die Reiter wechsle." Deshalb steht der
// Schlüssel auf dem KERN der Liste — alle Reiter einer Themen-Card teilen
// einen Merkplatz. Genau hier lag der Fehler: #1918 hat den VERGLEICH
// reiter-unabhängig gemacht (listenKern), den Schlüssel nicht. Geschrieben
// wurde unter `…@list:topic:x:agent`, gelesen unter `…@list:topic:x` — der
// Merkplatz je Liste traf nie, und es zählte nur der gemeinsame Pfad-
// Schlüssel, um den sich alle Reiter stritten.
export function sitzungsSchluessel(pfad, liste = null) {
  return `stack.${pfad}${liste ? `@${listenKern(liste)}` : ""}`
}

export function dauerSchluessel(pfad, liste = null) {
  return `stack.last.${pfad}${liste ? `@${listenKern(liste)}` : ""}`
}

// Nennt die Adresse NUR eine Einstiegsliste, ist sie ein Einstieg — dann darf
// der gemerkte Stapel dieser Liste die Adresse überstimmen.
export function nurEinstieg(urlStack) {
  const teile = String(urlStack || "").split(",").map(s => s.trim()).filter(Boolean)
  return teile.length === 1 ? einstiegsliste(teile) : null
}

// #1918 (Hans): „Wenn die Topic-Card den Stack eröffnet und ich dort
// Wissens-Cards geöffnet habe, dann sind diese nach einem Wechsel wieder
// geschlossen … Aufgaben-Cards bleiben dagegen stehen."
//
// Der Grund ist nicht die Art der Cards, sondern der REITER. Eine Themen-Card
// trägt ihren Reiter in der Kennung — `list:topic:<slug>:knowledge` —, nur der
// Aufgaben-Reiter kommt ohne Suffix (`list:topic:<slug>`, siehe
// topics/_index_list_blade). Beim Wiederaufruf von `/topics/<slug>` rendert der
// Server den Aufgaben-Reiter; der gemerkte Stand begann aber mit der
// knowledge-Variante, der Vergleich schlug fehl, und der Stand wurde
// verworfen. Im Aufgaben-Reiter stimmten die Kennungen zufällig überein —
// deshalb blieb dort alles stehen.
//
// Zwei Varianten derselben Themen-Liste sind dieselbe Liste. Genau diese
// Normalisierung gibt es im Stapel schon einmal (#354, für den Instanz-Zähler:
// „Tab-Suffix gilt nicht als Identitätswechsel") — sie steht jetzt hier als
// EINE Funktion, und der Zähler nutzt sie mit. Zwei Fassungen derselben Regel
// wären die Fehlerklasse aus #563.
//
// #2847 (aus immoOS #1691): Andere Listen tragen ihren Reiter seitdem hinter
// einem Punkt (`list:time_entries.task`, lib/stack_reiter) — auch das ist
// dieselbe Liste. Im DOM (data-uuid, Instanz-Zähler am Rücken) steht der Punkt
// nie; er kommt nur in gemerkten Ständen und Adressen vor.
const LISTEN_REITER = /^(list:[^:.]+)\.[a-z0-9_]+$/

export function listenKern(id) {
  const s = String(id || "")
  if (!s) return ""
  if (s.startsWith("list:topic:")) {
    const rest = s.slice("list:topic:".length)
    const trenner = rest.indexOf(":")
    return `list:topic:${trenner > 0 ? rest.slice(0, trenner) : rest}`
  }
  const m = s.match(LISTEN_REITER)
  return m ? m[1] : s
}

// #1927: Nennt diese Kennung einen Reiter? (Themen-Listen nach dem
// Doppelpunkt, seit #2847 andere Listen nach dem Punkt.) Entscheidet beim Wiederherstellen, ob die ADRESSE den Reiter
// vorgibt — dann zählt der gerenderte Reiter — oder ob der gemerkte gilt.
export function nenntReiter(liste) {
  return !!liste && listenKern(liste) !== liste
}

// Darf ein unter dem Pfad-Schlüssel gefundener Stand für `liste` gelten?
// Nur, wenn er mit derselben Liste beginnt — sonst holte „Wissen" den
// Personen-Stapel. Reiter-Varianten derselben Themen-Liste zählen als
// dieselbe (#1918).
export function passtZurListe(stand, liste) {
  if (!stand) return false
  const gemerkt = einstiegsliste(String(stand).split(","))
  if (!gemerkt || !liste) return false
  return listenKern(gemerkt) === listenKern(liste)
}

// #1992 V1 (Hans: „kann er dann schneller geladen werden?"): Die Adresse, auf
// die ein Listen-Eintrag der Seitenleiste zeigt, nennt NUR den Pfad —
// `/topics/zuria`. Verlassen hatte man die Liste aber unter
// `/topics/zuria?stack=…`. Zwei Folgen:
//
//   1. Alles, was der Browser an Seiten vorhält, hängt an der Adresse. Bei
//      verschiedener Adresse kann nichts treffen.
//   2. Der Server rendert nur die Einstiegs-Card; den Rest holt der Client
//      danach einzeln nach — das sichtbare „nach und nach".
//
// Trägt der Eintrag den gemerkten Stapel in seine Adresse, fällt beides weg:
// Der Server liefert alle Karten in EINEM Aufruf, und die Adresse ist wieder
// dieselbe wie beim Verlassen.
//
// Reine Funktion: `lies` holt einen Schlüssel aus dem Speicher (der Aufrufer
// entscheidet, aus welchem). Rückgabe ist die fertige Adresse — unverändert,
// wenn nichts gemerkt ist oder die Adresse schon einen Stapel nennt.
export function adresseMitStapel(href, liste, lies) {
  if (!href || !liste || typeof lies !== "function") return href
  let url
  try { url = new URL(href, "http://x") } catch (_) { return href }
  if (url.searchParams.get("stack")) return href

  const pfad = url.pathname
  const stand = lies(sitzungsSchluessel(pfad, liste)) ||
                lies(dauerSchluessel(pfad, liste))
  if (!stand) return href
  // Der gemerkte Stand muss zu DIESER Liste gehören — sonst öffnete der
  // Eintrag den Stapel einer anderen.
  if (!passtZurListe(stand, liste)) return href

  url.searchParams.set("stack", stand)
  return `${url.pathname}${url.search}${url.hash}`
}

// #2367 (Hans): „In neuem Stack öffnen" — und „bitte den gemerkten Stack
// aufrufen, nicht neu bauen". Die Cards des neuen Stacks: Ist das Ziel eine
// Liste mit gemerktem Stapel, dieser Stapel; sonst nur das Ziel selbst.
// Nennt der Klick einen Reiter, gilt er (dieselbe Regel wie beim
// Wiederherstellen, #1927: die Adresse gibt den Reiter vor).
export function neuerStackKarten(ziel, gemerkt) {
  const id = String(ziel || "")
  if (!id) return []
  if (!einstiegsliste([ id ]) || !passtZurListe(gemerkt, id)) return [ id ]
  const karten = String(gemerkt).split(",").map(s => s.trim()).filter(Boolean)
  if (nenntReiter(id)) karten[0] = id
  return karten
}
