import { Controller } from "@hotwired/stimulus"

// #2278 Stufe 3: Gliederung eines Gesprächs. Ein Klick springt zum Abschnitt;
// liegt die Antwort noch im eingeklappten Stapel älterer Antworten (#2153),
// holt „alle" sie vorher hervor. Danach klappt die Antwort selbst auf.
export default class extends Controller {
  springen(event) {
    const ziel = document.getElementById(event.params.ziel)
    if (!ziel) return
    event.preventDefault()
    if (ziel.hidden) {
      ziel.closest("[data-controller~='antworten-nachruecken']")
        ?.querySelector("[data-antworten-nachruecken-target='zaehler']")?.click()
    }
    const klapp = this.application.getControllerForElementAndIdentifier(ziel, "disclosure")
    klapp?.expand?.()
    requestAnimationFrame(() => {
      ziel.scrollIntoView({ block: "start", behavior: "smooth" })
      ziel.classList.remove("section-flash")
      void ziel.offsetWidth
      ziel.classList.add("section-flash")
    })
  }
}
