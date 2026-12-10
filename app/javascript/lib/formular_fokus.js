// #2845 (aus immoOS #2359 übernommen; Hans dort: „Wenn ich ein Eigentumsverhältnis hinzufügen will, steht
// der Cursor im Datumsfeld. Stattdessen bitte ins Eigentümer-Feld setzen." —
// danach: „Dann gern einmal die Formulare durchgehen und das so einrichten.")
//
// Wohin der Cursor geht, wenn ein Plus/Aufklapp-Knopf ein Formular in der Card
// öffnet (shared/_bereich_formular_knopf, shared/_aufklapp_knopf). EINE Stelle
// für beide Knöpfe:
//   1. ein Feld mit `data-fokus-zuerst`, sonst
//   2. das erste sichtbare Feld — auch ein Personen-/Suchfeld. Bei Feldern auf
//      Basis von autocomplete_base kommt der Fokus still (`data-stiller-fokus`):
//      keine leere Suche, keine aufspringende Liste (der Grund für das
//      #1723-Gate); die Liste erscheint beim Tippen.
//   3. Andere Picker suchen schon beim Fokus (focus->…#fetch im Markup) — die
//      überspringt der Knopf weiter wie bisher und nimmt das nächste Feld.
export const STILL_FAEHIG = ["person-picker", "entity-picker", "personen-auswahl", "source-picker", "slug-autocomplete"]
const PICKER = "[data-controller*=picker],[data-controller*=auswahl],[data-controller*=autocomplete]"
const FELDER = "input:not([type=hidden]),select,textarea"

// #2845: Ein Picker ist nur, was IM Formular liegt (`grenze`) und einen
// echten Picker-Namen trägt. Der Teilstring-Selektor allein traf im Kern den
// ganzen Detailbereich der Aufgabe (`task-pickers-summary`) — jedes Feld darin
// galt als Picker, und der Cursor blieb auf dem Knopf (gemessen).
const PICKER_NAME = /-picker$|auswahl|autocomplete/

function stillFaehig(feld, grenze) {
  const picker = feld.closest(PICKER)
  if (!picker || (grenze && !grenze.contains(picker))) return null
  const namen = (picker.getAttribute("data-controller") || "").split(/\s+/)
  if (!namen.some((n) => PICKER_NAME.test(n))) return null
  return namen.some((n) => STILL_FAEHIG.includes(n))
}

export function fokusZiel(felder, grenze = null) {
  const markiert = felder.find((f) => f.hasAttribute("data-fokus-zuerst"))
  if (markiert) return { feld: markiert, still: stillFaehig(markiert, grenze) === true }
  for (const feld of felder) {
    const still = stillFaehig(feld, grenze)
    if (still === null) return { feld, still: false }
    if (still === true) return { feld, still: true }
  }
  return null
}

export function formularFokus(panel) {
  if (!panel || panel.hidden) return
  const felder = [...panel.querySelectorAll(FELDER)].filter((f) => !f.disabled && f.getClientRects().length > 0)
  const ziel = fokusZiel(felder, panel)
  if (!ziel) return
  if (ziel.still) ziel.feld.dataset.stillerFokus = "1"
  ziel.feld.focus()
}

if (typeof window !== "undefined") window.formularFokus = formularFokus
