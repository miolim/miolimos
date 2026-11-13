import { Controller } from "@hotwired/stimulus"
import { stapelOben, luftNachScroll, stapelWaehlen } from "lib/sticky_stapel"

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
//
// R2 (Hans): auch hierarchisch in Fäden. Die Fadenebene einer Zeile zählt die
// [data-faden] über ihr. Ab Ebene 2 entscheidet beim Scrollen
// lib/sticky_stapel#stapelWaehlen, welche Ebenen gerade kleben (die innersten
// zwei); die übrigen tragen data-stapel-weg und sind damit nicht sticky.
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
    this.beimScroll = () => { this.#luftKuerzen(); if (this.tief) this.#planen() }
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
      const klebt = el.hasAttribute("data-stapel-weg") || getComputedStyle(el).position === "sticky"
      if (!klebt) el.style.removeProperty("top")
      return klebt
    })
    this.ebenen = this.zeilen.map(el => ebeneVon(el, this.element))
    // Was endet, schiebt sich unter die Zeile darüber: z fällt mit der Tiefe.
    this.zeilen.forEach((el, i) => {
      const e = this.ebenen[i]
      if (e < 0) return
      const z = (el.dataset.stickyStapel === "antwort" ? 8 : 7) - 2 * e
      el.style.zIndex = String(Math.max(1, z))
    })
    this.tief = this.ebenen.some(e => e >= 2)
    if (!this.tief) this.zeilen.forEach(el => el.removeAttribute("data-stapel-weg"))
  }

  #rechnen() {
    const z = this.zeilen || []
    const basis = -parseFloat(getComputedStyle(this.element).paddingTop || "0")
    const hoehen = z.map(el => el.offsetHeight)
    const umfasst = (i, j) => !!z[i].parentElement?.contains(z[j])
    if (!this.tief) {
      const oben = stapelOben(z.length, i => hoehen[i], umfasst, basis)
      z.forEach((el, i) => { el.style.top = `${oben[i]}px` })
      return
    }
    // Lage messen nur für die tiefen Zeilen (nur die entscheiden).
    const s = this.element
    const ref = s.getBoundingClientRect().top + s.clientTop - basis
    const zeilen = z.map((el, i) => {
      const ebene = this.ebenen[i]
      if (ebene < 2) return { ebene, hoehe: hoehen[i], natuerlich: Infinity, ende: -Infinity }
      return { ebene, hoehe: hoehen[i],
               natuerlich: natuerlichOben(el) - ref,
               ende: el.parentElement.getBoundingClientRect().bottom - ref }
    })
    const { drin, oben } = stapelWaehlen(zeilen, umfasst, basis)
    z.forEach((el, i) => {
      el.toggleAttribute("data-stapel-weg", !drin[i])
      if (drin[i]) el.style.top = `${oben[i]}px`
    })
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

// -1: Titel und Antworten-Zeilen; 0: Hauptgespräch; 1: Nebenfaden … Ein
// Faden-Kopf gehört zur Ebene der Antwort, die ihn öffnet.
function ebeneVon(el, wurzel) {
  let n = 0
  for (let p = el.parentElement; p && p !== wurzel; p = p.parentElement) {
    if (p.hasAttribute("data-faden")) n++
  }
  return el.dataset.stickyStapel === "antwort" ? n : n - 1
}

// Wo die Zeile ohne Kleben stünde: unter dem vorigen sichtbaren Geschwister,
// sonst am Anfang des Elternelements.
function natuerlichOben(el) {
  const mt = parseFloat(getComputedStyle(el).marginTop) || 0
  let v = el.previousElementSibling
  while (v && v.getClientRects().length === 0) v = v.previousElementSibling
  if (v) return v.getBoundingClientRect().bottom + Math.max(mt, parseFloat(getComputedStyle(v).marginBottom) || 0)
  const p = el.parentElement
  const cs = getComputedStyle(p)
  return p.getBoundingClientRect().top + (parseFloat(cs.borderTopWidth) || 0) + (parseFloat(cs.paddingTop) || 0) + mt
}

function betrifft(knoten) {
  return knoten.nodeType === 1 &&
    (knoten.matches("[data-sticky-stapel]") || !!knoten.querySelector("[data-sticky-stapel]"))
}
