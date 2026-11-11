import { Controller } from "@hotwired/stimulus"
import { stapelOben, luftNachScroll } from "lib/sticky_stapel"

// #2325 (Hans): „Auf dem Desktop soll es beim Scrollen durch Antworten einen
// Sticky-Stapel geben" — Titel, Antworten-Kopf, Zeile „ältere Antworten",
// Kopf der aufgeklappten Antwort (bis zu deren Ende), Kopf des aufgeklappten
// Nebenfadens (bis zu dessen Ende).
//
// Sitzt am scrollenden Körper der Aufgaben-Card. Klebende Zeilen tragen
// `data-sticky-stapel` (Art als Wert); ob eine Zeile klebt, entscheidet das
// CSS (auf dem Handy und in verschachtelten Fäden nicht). Hier wird nur
// gerechnet, wie weit unten jede klebt (lib/sticky_stapel).
//
// Einklappen ohne Springen: Beim Klick in eine klebende Zeile merken wir uns,
// wo sie auf dem Schirm steht, und halten sie nach dem Klappen dort. Damit das
// auch am Ende der Card geht, kommt vorher Freiraum unter den Inhalt; nach dem
// Klappen bleibt davon nur, was gebraucht wird (Ziel `luft`).
export default class extends Controller {
  static targets = ["luft"]

  connect() {
    this.ro = new ResizeObserver(() => this.#planen())
    this.mo = new MutationObserver((eintraege) => {
      if (eintraege.some(e => [...e.addedNodes, ...e.removedNodes].some(betrifft))) this.#planen(true)
    })
    this.mo.observe(this.element, { childList: true, subtree: true })
    this.vorKlick  = (e) => this.#merken(e)
    this.nachKlick = () => this.#halten()
    this.beimScroll = () => this.#luftKuerzen()
    this.beiGroesse = () => this.#planen(true)
    this.element.addEventListener("click", this.vorKlick, true)
    this.element.addEventListener("click", this.nachKlick)
    this.element.addEventListener("scroll", this.beimScroll, { passive: true })
    window.addEventListener("resize", this.beiGroesse)
    this.#planen(true)
  }

  disconnect() {
    this.ro.disconnect()
    this.mo.disconnect()
    this.element.removeEventListener("click", this.vorKlick, true)
    this.element.removeEventListener("click", this.nachKlick)
    this.element.removeEventListener("scroll", this.beimScroll)
    window.removeEventListener("resize", this.beiGroesse)
    if (this.rahmen) cancelAnimationFrame(this.rahmen)
  }

  // ── Rechnen ───────────────────────────────────────────────────────────

  #planen(neuSammeln = false) {
    this.neuSammeln ||= neuSammeln
    if (this.rahmen) return
    this.rahmen = requestAnimationFrame(() => {
      this.rahmen = null
      if (this.neuSammeln) this.#sammeln()
      this.neuSammeln = false
      this.#rechnen()
    })
  }

  #sammeln() {
    this.ro.disconnect()
    const alle = [...this.element.querySelectorAll("[data-sticky-stapel]")]
    alle.forEach(el => this.ro.observe(el))
    // Was laut CSS nicht klebt (Handy, verschachtelte Fäden), bekommt kein
    // top — sonst stünde ein alter Wert da, wenn es wieder klebt.
    this.zeilen = alle.filter(el => {
      const klebt = getComputedStyle(el).position === "sticky"
      if (!klebt) el.style.removeProperty("top")
      return klebt
    })
  }

  #rechnen() {
    const z = this.zeilen || []
    const basis = -parseFloat(getComputedStyle(this.element).paddingTop || "0")
    const hoehen = z.map(el => el.offsetHeight)
    const oben = stapelOben(z.length, i => hoehen[i], (i, j) => !!z[i].parentElement?.contains(z[j]), basis)
    z.forEach((el, i) => { el.style.top = `${oben[i]}px` })
  }

  // ── Einklappen ohne Springen ─────────────────────────────────────────

  #merken(event) {
    const anker = event.target.closest?.("[data-sticky-stapel]")
    if (!anker || !this.element.contains(anker) || !this.hasLuftTarget) return
    this.anker = anker
    this.ankerOben = anker.getBoundingClientRect().top
    // Vorab genug Luft, damit der Browser beim Klappen nichts abschneidet
    // (sonst springt alles, bevor wir messen können).
    this.#luft(this.#luftJetzt() + this.element.clientHeight)
  }

  #halten() {
    const anker = this.anker
    if (!anker) return
    this.anker = null
    if (anker.isConnected) {
      const versatz = anker.getBoundingClientRect().top - this.ankerOben
      if (Math.abs(versatz) > 0.5) this.element.scrollTop += versatz
    }
    this.#luftKuerzen()
  }

  #luftKuerzen() {
    const luft = this.#luftJetzt()
    if (!luft) return
    const s = this.element
    this.#luft(luftNachScroll({ scrollTop: s.scrollTop, clientHeight: s.clientHeight, scrollHeight: s.scrollHeight, luft }))
  }

  #luftJetzt() {
    return this.hasLuftTarget ? (parseFloat(this.luftTarget.style.height) || 0) : 0
  }

  #luft(px) {
    if (!this.hasLuftTarget) return
    this.luftTarget.style.height = px > 0 ? `${px}px` : ""
  }
}

function betrifft(knoten) {
  return knoten.nodeType === 1 &&
    (knoten.matches("[data-sticky-stapel]") || !!knoten.querySelector("[data-sticky-stapel]"))
}
