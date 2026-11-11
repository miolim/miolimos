import { Controller } from "@hotwired/stimulus"
import { freilegenUndZeigen } from "lib/freilegen"

// #2321 (Hans): Nebenfäden-Card. „Wenn man durch die Card scrollt, werden die
// Nebenfäden, die eben an der entsprechenden Stelle auftauchen, dann rechts
// mitgescrollt und angezeigt."
//
// Variante „Folgen" (mit Hans abgestimmt): Die Fäden stehen nach Auftreten.
// Scrollt die Quelle, rollt diese Card so, dass der Faden zur obersten
// sichtbaren Stelle oben steht; Fäden, deren Stelle im Blick ist, sind
// hervorgehoben. Kein exaktes Ausrichten auf Höhe der Markierung — das
// müsste bei jedem Auf-/Zuklappen und Live-Update neu rechnen und spränge.
//
// Alles hört am document mit (Scroll mit capture, Klick), nicht an der
// Quelle selbst: Ein Morph kann deren Elemente ersetzen, dort angehängte
// Listener wären still weg (#2002). Gefunden wird die Quelle jedes Mal neu
// über ihr data-uuid.
//
// Nicht gefolgt wird,
//   - in der zeitlichen Ordnung (da gibt es keine Entsprechung),
//   - auf dem Handy (eine Card im Blick, kein Nebeneinander),
//   - solange Maus oder Fokus in dieser Card sind (man liest/schreibt hier;
//     die Card darf einem nicht unter dem Cursor wegrollen).
export default class extends Controller {
  static targets = ["scroller", "liste"]
  static values  = { quelle: String }

  connect() {
    this.beimScrollen = (e) => this.#scrollGesehen(e)
    this.beimKlick    = (e) => this.#klickGesehen(e)
    document.addEventListener("scroll", this.beimScrollen, true)
    document.addEventListener("click", this.beimKlick, true)
    this.letzterErster = null
    requestAnimationFrame(() => this.#folgen(this.#quellScroller()))
  }

  disconnect() {
    document.removeEventListener("scroll", this.beimScrollen, true)
    document.removeEventListener("click", this.beimKlick, true)
  }

  // Ordnung: nach Auftreten ↔ zeitlich. Cookie → der Server rendert die
  // Klasse beim nächsten Mal selbst (morph-fest); hier sofort gespiegelt.
  ordnungWechseln() {
    const zeit = !this.#zeitlich()
    if (this.hasListeTarget) this.listeTarget.classList.toggle("feed-zeitlich", zeit)
    document.cookie = `faeden_ordnung=${zeit ? "zeit" : "auftreten"}; path=/; max-age=31536000; samesite=lax`
    if (this.hasScrollerTarget) this.scrollerTarget.scrollTo({ top: 0 })
    if (!zeit) {
      this.letzterErster = null
      this.#folgen(this.#quellScroller())
    }
  }

  // Sprung vom Faden zu seiner Stelle bzw. Antwort in der Quelle.
  zurQuelle(event) {
    const eintrag = event.currentTarget.closest("[data-feed-dom]")
    const ziel = eintrag && this.#quellKarte()?.querySelector(eintrag.dataset.feedDom)
    if (!ziel) return
    event.preventDefault()
    // #2321 R1: Die Antwort kann zugeklappt, im Stapel älterer Antworten
    // oder in einem zugeklappten Antworten-Bereich liegen — erst freilegen.
    freilegenUndZeigen(ziel, (el, name) => this.application.getControllerForElementAndIdentifier(el, name))
  }

  // ── intern ────────────────────────────────────────────────────────────

  #scrollGesehen(event) {
    const karte = this.#quellKarte()
    if (!karte || !(event.target instanceof Element) || !karte.contains(event.target)) return
    if (this.rahmen) return
    this.rahmen = requestAnimationFrame(() => {
      this.rahmen = null
      this.#folgen(event.target)
    })
  }

  // Klick auf eine Marke `↳N` (oder den Zähler einer Antwort) in der Quelle
  // → hier zum Faden scrollen.
  #klickGesehen(event) {
    const marke = event.target.closest?.("[data-faden-ziel]")
    if (!marke || !this.#quellKarte()?.contains(marke)) return
    const eintrag = this.#eintrag(marke.dataset.fadenZiel)
    if (!eintrag) return
    event.preventDefault()
    event.stopPropagation()
    eintrag.scrollIntoView({ block: "start", behavior: "smooth" })
    this.#aufleuchten(eintrag, "feed-angesprungen")
  }

  #folgen(scroller) {
    if (!scroller || !this.hasListeTarget) return
    const karte = this.#quellKarte()
    if (!karte) return
    const oben  = scroller.getBoundingClientRect().top
    const unten = scroller.getBoundingClientRect().bottom
    let erster = null
    let zuletztDarueber = null
    this.listeTarget.querySelectorAll("[data-feed-dom]").forEach(eintrag => {
      const anker = karte.querySelector(eintrag.dataset.feedDom)
      if (!anker) { eintrag.classList.remove("feed-im-blick"); return }
      const r = anker.getBoundingClientRect()
      const imBlick = r.bottom > oben && r.top < unten
      eintrag.classList.toggle("feed-im-blick", imBlick)
      if (imBlick && !erster) erster = eintrag
      if (r.bottom <= oben) zuletztDarueber = eintrag
    })
    const ziel = erster || zuletztDarueber
    if (!ziel || ziel === this.letzterErster) return
    if (this.#zeitlich() || this.#mobil() || this.#beschaeftigt()) return
    this.letzterErster = ziel
    if (!this.hasScrollerTarget) return
    const abstand = ziel.getBoundingClientRect().top - this.scrollerTarget.getBoundingClientRect().top - 8
    this.scrollerTarget.scrollBy({ top: abstand, behavior: "smooth" })
  }

  #quellKarte() {
    return document.querySelector(`.stack-card[data-uuid="${CSS.escape(this.quelleValue)}"]`)
  }

  // Der scrollende Körper der Quell-Card (beim ersten Ausrichten).
  #quellScroller() {
    return this.#quellKarte()?.querySelector(".overflow-y-auto")
  }

  #eintrag(ziel) {
    if (!this.hasListeTarget) return null
    return this.listeTarget.querySelector(`[data-feed-ziel="${CSS.escape(ziel)}"]`)
  }

  #zeitlich() {
    return this.hasListeTarget && this.listeTarget.classList.contains("feed-zeitlich")
  }

  #mobil() {
    return window.matchMedia("(max-width: 767px)").matches
  }

  #beschaeftigt() {
    return this.element.matches(":hover") || this.element.contains(document.activeElement)
  }

  #aufleuchten(el, klasse) {
    el.classList.remove(klasse)
    void el.offsetWidth
    el.classList.add(klasse)
  }
}
