import { Controller } from "@hotwired/stimulus"
import { hilfeAngeheftet, hilfeAnheften } from "lib/hilfe_anheften"

// #2847 (aus immoOS #1722 übernommen; Hans dort): „Ich möchte oben in der Card-Toolbar noch einmal das
// Fragezeichen-Icon haben. Wenn man es anklickt, wird es rot, wenn man es
// erneut anklickt, wird es wieder neutral."
//
// Der Knopf schaltet nur den Zustand (je Browser-Tab, Hans: a) und meldet ihn;
// Umordnen und Nachziehen macht der Stack (blade_stack_controller, Ereignis
// `hilfe:angeheftet`). Tauscht der Stack den Inhalt der Hilfe-Card aus, kommt
// der Knopf neu — er liest den Zustand beim Verbinden wieder.
export default class extends Controller {
  connect() {
    this._zeigen(hilfeAngeheftet())
  }

  umschalten(event) {
    event.preventDefault()
    const an = !hilfeAngeheftet()
    hilfeAnheften(an)
    this._zeigen(an)
    window.dispatchEvent(new CustomEvent("hilfe:angeheftet", { detail: { an } }))
  }

  _zeigen(an) {
    this.element.classList.toggle("text-rose-600", an)
    this.element.classList.toggle("text-slate-400", !an)
    this.element.setAttribute("aria-pressed", an ? "true" : "false")
  }
}
