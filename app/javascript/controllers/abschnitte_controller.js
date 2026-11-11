import { Controller } from "@hotwired/stimulus"
import { freilegenUndZeigen } from "lib/freilegen"

// #2278 Stufe 3: Gliederung eines Gesprächs. Ein Klick springt zum Abschnitt;
// liegt die Antwort noch im eingeklappten Stapel älterer Antworten (#2153),
// holt „alle" sie vorher hervor. Danach klappt die Antwort selbst auf.
export default class extends Controller {
  springen(event) {
    const ziel = document.getElementById(event.params.ziel)
    if (!ziel) return
    event.preventDefault()
    // #2321 R1: Freilegen (Stapel, Bereich, Karte) steht jetzt in lib/freilegen.
    freilegenUndZeigen(ziel, (el, name) => this.application.getControllerForElementAndIdentifier(el, name), { block: "start" })
  }
}
