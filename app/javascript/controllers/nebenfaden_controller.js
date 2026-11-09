import { Controller } from "@hotwired/stimulus"

// #2278 (Hans): „Nebenfrage hier stellen" an einer Antwort. Blendet die
// Nebenfaden-Zeile ein (ohne Nebenfaden ist sie versteckt), klappt sie auf und
// setzt den Cursor ins Eingabefeld. Der Inhalt kommt per lazy turbo-frame;
// ist er noch nicht geladen, holen wir ihn mit `fokus=1` (der Server schaltet
// dann den Autofokus des Editors ein), sonst fokussieren wir direkt.
export default class extends Controller {
  static targets = ["zeile", "frame", "verwerfen"]
  // #2278 R3: Stellen-Fäden tragen ihre Speicher-Schlüssel selbst (der
  // Nebenfaden einer ganzen Antwort leitet sie aus der Karten-id ab).
  static values  = { entwurf: String, merk: String }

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
    const entwurf = this.hasEntwurfValue ? this.entwurfValue : `draft:reply.ki.${uuid}.body`
    const merk    = this.hasMerkValue ? this.merkValue : `nebenfaden.${uuid}`
    try {
      localStorage.removeItem(entwurf)
      localStorage.removeItem(merk)
    } catch { /* privates Fenster */ }
    klapp?.collapseIfOpen?.()
    this.zeileTarget.classList.add("hidden")
    if (this.hasFrameTarget) {
      this.frameTarget.innerHTML = ""
      this.frameTarget.removeAttribute("complete")
      this.frameTarget.setAttribute("loading", "lazy")
    }
  }

  // #2278 R3: „↳" vor einem Stellen-Faden — zur Markierung springen und sie
  // kurz aufleuchten lassen (die Zeile steht unter dem Absatz, die Stelle
  // selbst kann weiter oben im Absatz liegen).
  zurStelle(event) {
    const anker = this.element.dataset.stelleFaden
    const ziel = anker && document.getElementById(anker)
    if (!ziel) return
    event.preventDefault()
    ziel.scrollIntoView({ block: "center", behavior: "smooth" })
    ziel.classList.remove("section-flash")
    void ziel.offsetWidth
    ziel.classList.add("section-flash")
  }

  #fokus(frame) {
    requestAnimationFrame(() => {
      const ziel = frame.querySelector(".cm-content") || frame.querySelector("textarea")
      ziel?.focus()
      ziel?.scrollIntoView({ block: "nearest" })
    })
  }
}
