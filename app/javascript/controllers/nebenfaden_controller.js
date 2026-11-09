import { Controller } from "@hotwired/stimulus"

// #2278 (Hans): „Nebenfrage hier stellen" an einer Antwort. Blendet die
// Nebenfaden-Zeile ein (ohne Nebenfaden ist sie versteckt), klappt sie auf und
// setzt den Cursor ins Eingabefeld. Der Inhalt kommt per lazy turbo-frame;
// ist er noch nicht geladen, holen wir ihn mit `fokus=1` (der Server schaltet
// dann den Autofokus des Editors ein), sonst fokussieren wir direkt.
export default class extends Controller {
  static targets = ["zeile", "frame"]

  oeffnen() {
    if (!this.hasZeileTarget) return
    this.zeileTarget.classList.remove("hidden")
    const klapp = this.application.getControllerForElementAndIdentifier(this.zeileTarget, "disclosure")
    klapp?.expand()
    if (!this.hasFrameTarget) return
    const frame = this.frameTarget
    if (frame.querySelector(".cm-content, textarea")) {
      this.#fokus(frame)
      return
    }
    const url = new URL(frame.getAttribute("src"), window.location.origin)
    url.searchParams.set("fokus", "1")
    frame.addEventListener("turbo:frame-load", () => this.#fokus(frame), { once: true })
    frame.setAttribute("loading", "eager")
    frame.setAttribute("src", url.pathname + url.search)
  }

  #fokus(frame) {
    requestAnimationFrame(() => {
      const ziel = frame.querySelector(".cm-content") || frame.querySelector("textarea")
      ziel?.focus()
      ziel?.scrollIntoView({ block: "nearest" })
    })
  }
}
