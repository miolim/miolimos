import { Controller } from "@hotwired/stimulus"

// #2512 (Hans): Die Antwort-Card einer Aufgabe — „Schließen entweder aktiv
// durch den Nutzer oder beim Absenden der Antwort."
//
// Sitzt am Formular in der Card. Nach erfolgreichem Absenden (Veröffentlichen
// oder Entwurf speichern) schließt die Card sich selbst und gibt den Fokus an
// ihre Aufgabe zurück; der Thread rollt zur neuen Antwort. Beim Verschwinden —
// egal wie — meldet sie sich ab, damit der Schlitz im Thread den Entwurf
// übernimmt (antwort_schlitz_controller).
export default class extends Controller {
  static values = { wirt: String }

  connect() {
    this._onEnde = (e) => {
      if (e.detail?.success === false) return
      // Erst den Rest von Turbo (Entwurf löschen, Thread neu zeichnen) laufen
      // lassen, dann schließen.
      requestAnimationFrame(() => requestAnimationFrame(() => this._schliessen()))
    }
    this.element.addEventListener("turbo:submit-end", this._onEnde)
  }

  disconnect() {
    this.element.removeEventListener("turbo:submit-end", this._onEnde)
    const wirt = this.wirtValue
    // Nach dem Entfernen melden — dann sieht der Schlitz den gesicherten Stand.
    setTimeout(() => window.dispatchEvent(new CustomEvent("antwort-card:zu", { detail: { wirt } })), 0)
  }

  _schliessen() {
    if (!this.element.isConnected) return
    this.element.dispatchEvent(new CustomEvent("stack-card:schliessen", {
      bubbles: true, detail: { fokus: this.wirtValue }
    }))
    // Im Thread zur jüngsten Antwort rollen.
    const thread = document.querySelector(`.stack-card[data-uuid="${CSS.escape(this.wirtValue)}"]`)
    const liste  = thread?.querySelectorAll("turbo-frame[id^='task_replies_list_frame_'] li[id^='reply_']")
    const letzte = liste?.length ? liste[liste.length - 1] : null
    letzte?.scrollIntoView({ block: "nearest", behavior: "smooth" })
  }
}
