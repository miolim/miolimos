import { Controller } from "@hotwired/stimulus"
import { freilegenUndZeigen } from "lib/freilegen"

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

  // #2278 (Hans: Startpunkt eines Nebenfadens klarer): Markierung und
  // Fadenkopf leuchten gegenseitig auf — Maus auf der Zeile hebt die Stelle
  // hervor, Maus auf der Stelle die Zeile. Nur für Stellen-Fäden. Die
  // Markierung hört über einen Listener am document mit, nicht an ihr selbst:
  // Ein Morph kann das <mark> ersetzen, ein dort angehängter Listener wäre
  // dann still weg (#2002). Hervorhebung = Klassen, kein angebautes Markup.
  connect() {
    if (!this.element.dataset.stelleFaden) return
    this.ueberZeile = () => this.#stelle()?.classList.add("stelle-leuchtet")
    this.ausZeile   = () => this.#stelle()?.classList.remove("stelle-leuchtet")
    this.ueberStelle = (e) => { if (this.#istStelle(e.target)) this.element.classList.add("faden-leuchtet") }
    this.ausStelle   = (e) => {
      if (this.#istStelle(e.target) && !this.#istStelle(e.relatedTarget)) this.element.classList.remove("faden-leuchtet")
    }
    this.element.addEventListener("mouseenter", this.ueberZeile)
    this.element.addEventListener("mouseleave", this.ausZeile)
    document.addEventListener("mouseover", this.ueberStelle)
    document.addEventListener("mouseout", this.ausStelle)
  }

  disconnect() {
    if (!this.ueberZeile) return
    this.ausZeile()
    this.element.removeEventListener("mouseenter", this.ueberZeile)
    this.element.removeEventListener("mouseleave", this.ausZeile)
    document.removeEventListener("mouseover", this.ueberStelle)
    document.removeEventListener("mouseout", this.ausStelle)
  }

  oeffnen() {
    if (!this.hasZeileTarget) return
    this.zeileTarget.classList.remove("hidden")
    // #2321: Bei offener Nebenfäden-Card sind Inline-Zeilen ausgeblendet —
    // eine gerade geöffnete bleibt sichtbar (Ausnahme im <style> der Card).
    this.zeileTarget.setAttribute("data-frisch", "")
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
    const ziel = this.#stelle()
    if (!ziel) return
    event.preventDefault()
    // #2321 R1: Die Stelle kann im Text einer zugeklappten Antwort liegen.
    freilegenUndZeigen(ziel, (el, name) => this.application.getControllerForElementAndIdentifier(el, name))
  }

  // Die Markierung zu diesem Faden — zuerst im selben gerenderten Text (zwei
  // offene Cards derselben Aufgabe tragen dieselben ids), sonst seitenweit.
  #stelle() {
    const anker = this.element.dataset.stelleFaden
    if (!anker) return null
    const sel = `[id="${CSS.escape(anker)}"]`
    // #2321: In der Nebenfäden-Card liegt die Stelle in deren Quell-Card.
    const quelle = this.element.closest("[data-nebenfaden-feed-quelle-value]")?.dataset.nebenfadenFeedQuelleValue
    const bereich = this.element.closest(".markdown-body") ||
      (quelle && document.querySelector(`.stack-card[data-uuid="${CSS.escape(quelle)}"]`))
    return bereich?.querySelector(sel) || document.getElementById(anker)
  }

  #istStelle(knoten) {
    const ziel = knoten?.closest?.(`[id="${CSS.escape(this.element.dataset.stelleFaden)}"]`)
    return !!ziel && ziel === this.#stelle()
  }

  #fokus(frame) {
    requestAnimationFrame(() => {
      const ziel = frame.querySelector(".cm-content") || frame.querySelector("textarea")
      ziel?.focus()
      ziel?.scrollIntoView({ block: "nearest" })
    })
  }
}
