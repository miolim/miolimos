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
export function sitzungsSchluessel(pfad, liste = null) {
  return `stack.${pfad}${liste ? `@${liste}` : ""}`
}

export function dauerSchluessel(pfad, liste = null) {
  return `stack.last.${pfad}${liste ? `@${liste}` : ""}`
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
export function listenKern(id) {
  const s = String(id || "")
  if (!s) return ""
  if (s.startsWith("list:topic:")) {
    const rest = s.slice("list:topic:".length)
    const trenner = rest.indexOf(":")
    return `list:topic:${trenner > 0 ? rest.slice(0, trenner) : rest}`
  }
  return s
}

// #1927 (Hans): „Wenn ich den Stack wieder aufrufe, ist die Card weg."
//
// Gemessen an seiner Adresse: GESCHRIEBEN wurde der Merkplatz je Liste unter
// der Kennung MIT Reiter (`…@list:topic:zuria:agent`), GELESEN beim
// Wiederaufruf aber unter der Kennung OHNE (`…@list:topic:zuria`) — denn
// `/topics/<slug>` rendert serverseitig den Vorgabe-Reiter. Der Merkplatz je
// Liste traf damit nie; es zählte nur der alte, gemeinsame Pfad-Schlüssel, und
// um den streiten sich alle Reiter desselben Themas: wer zuletzt da war,
// überschrieb den Stapel des anderen. Das war der Rest von #1918 — dort wurde
// der VERGLEICH reiter-unabhängig, der SCHLÜSSEL nicht.
//
// Jeder Reiter behält jetzt seinen eigenen Merkplatz. Ein gemeinsamer je Thema
// kann es nicht sein: Die Zusatz-Cards eines Reiters gehören zu SEINEM
// Zusammenhang — sie unter einem anderen anzuhängen wäre falsch, sie zu
// verwerfen wäre genau der Verlust aus #1927.
//
// Damit #1918 erfüllt bleibt, merkt sich der Stapel zusätzlich, welcher Reiter
// des Pfads der letzte war.
export function reiterZeigerSchluessel(pfad) {
  return `stack.tab.${pfad}`
}

// Nennt diese Kennung einen Reiter? (Nur Themen-Listen können einen tragen.)
export function nenntReiter(liste) {
  return !!liste && listenKern(liste) !== liste
}

// Welche Listen-Kennung ist beim LESEN gemeint?
//   • Nennt die gerenderte Liste einen Reiter, gewinnt sie (die Adresse zählt).
//   • Nennt sie keinen (Vorgabe-Reiter des Servers), gilt der zuletzt benutzte
//     Reiter desselben Themas — so kommen Hans' Wissens-Cards nach einem
//     Wechsel zurück (#1918).
export function leseListe(liste, zeiger = null) {
  if (!liste) return null
  if (listenKern(liste) !== liste) return liste
  if (zeiger && listenKern(zeiger) === listenKern(liste)) return zeiger
  return liste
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
