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

// Darf ein unter dem Pfad-Schlüssel gefundener Stand für `liste` gelten?
// Nur, wenn er mit derselben Liste beginnt — sonst holte „Wissen" den
// Personen-Stapel.
export function passtZurListe(stand, liste) {
  if (!stand) return false
  return einstiegsliste(String(stand).split(",")) === liste
}
