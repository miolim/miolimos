import { Controller } from "@hotwired/stimulus"

// #2278 (Hans): „Nebenfrage hier stellen" an einer Antwort. Blendet die
// Nebenfaden-Zeile ein (ohne Nebenfaden ist sie versteckt), klappt sie auf und
// setzt den Cursor ins Eingabefeld. Der Inhalt kommt per lazy turbo-frame;
// ist er noch nicht geladen, holen wir ihn mit `fokus=1` (der Server schaltet
// dann den Autofokus des Editors ein), sonst fokussieren wir direkt.
export default class extends Controller {
  static targets = ["zeile", "frame", "verwerfen"]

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
    const neu = url.pathname + url.search
    // Nach „Verwerfen" steht dieselbe Adresse schon da — dann neu laden.
    if (frame.getAttribute("src") === neu) frame.reload()
    else frame.setAttribute("src", neu)
  }

  // #2278 R2 (Hans): Leeren Nebenfaden verwerfen — Zeile wieder ausblenden,
  // ungesendeten Text löschen, Frame leeren (beim nächsten Öffnen lädt er
  // frisch). Steht schon eine Antwort darin (z. B. gerade abgeschickt), wird
  // nichts verworfen — nur zugeklappt.
  verwerfen() {
    if (!this.hasZeileTarget) return
    const klapp = this.application.getControllerForElementAndIdentifier(this.zeileTarget, "disclosure")
    if (this.hasFrameTarget && this.frameTarget.querySelector("[id^='reply_']")) {
      klapp?.collapseIfOpen?.()
      if (this.hasVerwerfenTarget) this.verwerfenTarget.hidden = true
      return
    }
    const uuid = this.element.id.replace(/^reply_/, "")
    try {
      localStorage.removeItem(`draft:reply.ki.${uuid}.body`)
      localStorage.removeItem(`nebenfaden.${uuid}`)
    } catch { /* privates Fenster */ }
    klapp?.collapseIfOpen?.()
    this.zeileTarget.classList.add("hidden")
    if (this.hasFrameTarget) {
      this.frameTarget.innerHTML = ""
      this.frameTarget.removeAttribute("complete")
      this.frameTarget.setAttribute("loading", "lazy")
    }
  }

  #fokus(frame) {
    requestAnimationFrame(() => {
      const ziel = frame.querySelector(".cm-content") || frame.querySelector("textarea")
      ziel?.focus()
      ziel?.scrollIntoView({ block: "nearest" })
    })
  }
}
