// #2493 (Hans): Eine Card am Rücken (Spine) per Maus an eine andere Stelle im
// Stack ziehen — das Gegenstück zu STRG+UMSCHALT+←/→.
//
// Der erste Versuch (#298, Mai 2026) klappte während des Ziehens die ECHTEN
// Cards ein und ließ eine Sortier-Bibliothek sie umhängen. Das zog alles nach,
// was am Stack hängt: Breiten-Übergänge, festgehaltene Rücken, den Beobachter,
// der jede umgehängte Card für eine neue hält. Hans ließ es zurückbauen („viele
// Folgeprobleme“).
//
// Diesmal bleibt der Stack während des Ziehens UNBERÜHRT. Über ihm liegt eine
// Überlagerung mit einem Streifen je Card; nur die Streifen bewegen sich. Erst
// beim Loslassen wird die Card EINMAL umgehängt — genau der Schritt, den das
// Verschieben per Tastatur seit #293 macht (`_moveActiveCardPosition`).
//
// Enthaltene Methoden:
//   _ziehenAn / _ziehenAus   — Hörer an- und abmelden (connect/disconnect)
//   _ziehenDruck             — Maustaste auf einem Rücken: Ziehen vormerken
//   _ziehenBeginnen          — Schwelle überschritten: Überlagerung aufbauen
//   _ziehenBewegen           — Zielstelle aus der Zeigerposition
//   _ziehenLoslassen         — Card umhängen, fokussieren, aufklappen
//   _ziehenAbbruch           — Escape, Fensterwechsel: alles zurück

import { istZiehen, reiheLinks, zielIndex, reihenfolge, einfuegenVor, bewegt } from "lib/stack_ziehen"
import { bloecke } from "lib/stack_anhaengsel"

const STREIFEN = 28   // Breite eines Rückens (w-7)
// Nach dem Loslassen bleibt der Rücken noch so lange violett, dann blendet er
// in NACHKLANG_AUS aus — man sieht, wo die Card gelandet ist (Hans, #2493).
const NACHKLANG    = 1200
const NACHKLANG_AUS = 400

export const BladeStackZiehenMixin = {
  _ziehenAn() {
    if (!this.hasContainerTarget) return
    this._ziehDruck = (e) => this._ziehenDruck(e)
    this.containerTarget.addEventListener("pointerdown", this._ziehDruck)
  },

  _ziehenAus() {
    if (this._ziehDruck && this.hasContainerTarget) {
      this.containerTarget.removeEventListener("pointerdown", this._ziehDruck)
    }
    this._ziehenAufraeumen()
    this._ziehenNachklangEnde()
  },

  _ziehenDruck(event) {
    if (this._zieh) return
    if (event.button !== 0 || event.pointerType === "touch") return
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
    if (!this._isDesktop()) return
    const spine = event.target.closest?.(".stack-spine")
    if (!spine || !this.containerTarget.contains(spine)) return
    // Knöpfe und Links am Rücken (Kopieren, Themenpunkte, Schließen) bleiben,
    // was sie sind.
    const bedienung = event.target.closest("button, a, input, select, textarea, [role='button']")
    if (bedienung && spine.contains(bedienung)) return
    const card = spine.closest(".stack-card")
    const cards = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
    if (!card || cards.length < 2) return
    // #2512: Ein Anhängsel (Antwort-Card) zieht man nicht allein — es folgt
    // seiner Aufgabe. Ein Klick auf seinen Rücken bleibt ein Klick.
    if (card.dataset.haengtAn && cards.some(c => c.dataset.uuid === card.dataset.haengtAn)) return

    const z = this._zieh = { card, cards, von: cards.indexOf(card), nach: cards.indexOf(card),
                             x0: event.clientX, y0: event.clientY, aktiv: false }
    z.bewegen   = (e) => this._ziehenBewegen(e)
    z.loslassen = (e) => this._ziehenLoslassen(e)
    z.abbruch   = () => this._ziehenAbbruch()
    z.taste     = (e) => {
      if (e.key !== "Escape") return
      // Escape gehört sonst dem Stack (Card schließen) — hier bricht es nur ab.
      e.preventDefault()
      e.stopImmediatePropagation()
      this._ziehenAbbruch()
    }
    window.addEventListener("pointermove", z.bewegen)
    window.addEventListener("pointerup", z.loslassen)
    window.addEventListener("pointercancel", z.abbruch)
    window.addEventListener("blur", z.abbruch)
    window.addEventListener("keydown", z.taste, true)
  },

  _ziehenBewegen(event) {
    const z = this._zieh
    if (!z) return
    if (!z.aktiv) {
      if (!istZiehen(event.clientX - z.x0, event.clientY - z.y0)) return
      this._ziehenBeginnen(event)
    }
    event.preventDefault()
    const nach = zielIndex(event.clientX, z.links, STREIFEN, z.cards.length)
    if (nach === z.nach) return
    z.nach = nach
    this._ziehenAnordnen()
  },

  // Überlagerung aufbauen: ein Streifen je Card, zunächst dort, wo der echte
  // Rücken gerade steht — im nächsten Bild schnurren sie zur Reihe zusammen.
  _ziehenBeginnen(event) {
    const z = this._zieh
    z.aktiv = true
    this._ziehenNachklangEnde()
    window.getSelection?.()?.removeAllRanges?.()
    const rahmen = this.containerTarget.getBoundingClientRect()
    z.links = reiheLinks(event.clientX, z.von, STREIFEN, z.cards.length,
                         Math.max(rahmen.left, 0), Math.min(rahmen.right, window.innerWidth))

    const lage = document.createElement("div")
    lage.className = "stack-zieh-lage"
    lage.dataset.stackZiehLage = ""
    Object.assign(lage.style, { left: `${rahmen.left}px`, top: `${rahmen.top}px`,
                                width: `${rahmen.width}px`, height: `${rahmen.height}px` })
    z.streifen = z.cards.map((card, i) => {
      const spine = card.querySelector(".stack-spine")
      const von   = spine?.getBoundingClientRect()
      const s = document.createElement("div")
      s.className = "stack-zieh-streifen"
      s.dataset.stackZiehStreifen = card.dataset.uuid || ""
      if (i === z.von) s.dataset.gezogen = ""
      if (spine) s.style.background = getComputedStyle(spine).backgroundColor
      s.style.left = `${(von ? von.left : rahmen.left) - rahmen.left}px`
      // Nur Bild und Text übernehmen — keine Knöpfe, keine data-Attribute:
      // Eine Kopie des Rückens brächte dessen Controller ein zweites Mal ins
      // Dokument.
      const bild = spine?.querySelector("svg")?.cloneNode(true)
      if (bild) {
        Array.from(bild.attributes).forEach((a) => { if (a.name.startsWith("data-")) bild.removeAttribute(a.name) })
        const halter = document.createElement("span")
        halter.className = "stack-zieh-bild"
        halter.append(bild)
        s.append(halter)
      }
      const text = document.createElement("span")
      text.className = "stack-zieh-text"
      text.textContent = spine?.getAttribute("title") || ""
      s.append(text)
      lage.append(s)
      return s
    })
    document.body.append(lage)
    z.lage = lage
    z.rahmenLinks = rahmen.left
    z.card.dataset.ziehQuelle = ""
    document.documentElement.dataset.kartenZiehen = ""
    // Erst ein Bild mit den Ausgangsplätzen malen lassen, dann zur Reihe.
    requestAnimationFrame(() => { if (this._zieh === z) this._ziehenAnordnen() })
  },

  // Streifen an ihre Plätze in der Reihe: die Reihenfolge, die nach dem
  // Loslassen gälte.
  _ziehenAnordnen() {
    const z = this._zieh
    if (!z?.streifen) return
    reihenfolge(z.cards.length, z.von, z.nach).forEach((ursprung, platz) => {
      z.streifen[ursprung].style.left = `${z.links - z.rahmenLinks + platz * STREIFEN}px`
    })
  },

  _ziehenLoslassen(event) {
    const z = this._zieh
    if (!z) return
    if (!z.aktiv) { this._ziehenAufraeumen(); return }   // nur ein Klick
    event.preventDefault()
    // Dem Loslassen folgt ein `click` auf dem Rücken — der würde die Card
    // (noch einmal) fokussieren bzw. ein-/ausklappen. Genau diesen einen
    // schlucken.
    const schlucken = (e) => { e.preventDefault(); e.stopImmediatePropagation() }
    window.addEventListener("click", schlucken, { capture: true, once: true })
    setTimeout(() => window.removeEventListener("click", schlucken, { capture: true }), 0)

    const { card, cards, von, nach } = z
    this._ziehenAufraeumen()
    this._ziehenNachklang(card)
    if (bewegt(von, nach)) {
      const vor = einfuegenVor(cards.length, von, nach)
      if (vor === null) cards[cards.length - 1].after(card)
      else cards[vor].before(card)
      this._bloeckeSchliessen()
    }
    // Wie beim Verschieben per Tastatur (#293 v3.1): Das Umhängen meldet der
    // Beobachter als „neue Card“ und setzt selbst einen Fokus. Wir setzen
    // unseren im nächsten Bild — dann haben wir das letzte Wort.
    requestAnimationFrame(() => {
      this._expandCard(card)
      this.setActiveCard(card)
      this._scrollCardIntoFocus(card)
    })
    if (bewegt(von, nach)) {
      this.pushTrailState()
      this.syncUrl({ pushHistory: false })
    }
  },

  // Rücken der abgelegten Card noch einen Augenblick violett halten, dann
  // ausblenden. Ein neues Ziehen beendet den alten Nachklang sofort.
  _ziehenNachklang(card) {
    this._ziehenNachklangEnde()
    card.dataset.ziehNachklang = ""
    const t1 = setTimeout(() => {
      // Die Ausblendzeit gibt es nur hier; die CSS-Regel liest sie.
      card.style.setProperty("--zieh-nachklang-aus", `${NACHKLANG_AUS}ms`)
      card.dataset.ziehNachklang = "aus"
      const t2 = setTimeout(() => this._ziehenNachklangEnde(), NACHKLANG_AUS)
      this._ziehNachklang = { card, timer: t2 }
    }, NACHKLANG)
    this._ziehNachklang = { card, timer: t1 }
  },

  _ziehenNachklangEnde() {
    const n = this._ziehNachklang
    if (!n) return
    clearTimeout(n.timer)
    delete n.card.dataset.ziehNachklang
    n.card.style.removeProperty("--zieh-nachklang-aus")
    this._ziehNachklang = null
  },

  // #2512: Nach dem Umhängen steht jedes Anhängsel wieder direkt rechts von
  // seinem Wirt — die gezogene Aufgabe nimmt ihre Antwort-Card mit, und wer
  // zwischen eine Aufgabe und ihre Antwort-Card fällt, landet dahinter.
  _bloeckeSchliessen() {
    bloecke(Array.from(this.containerTarget.querySelectorAll(".stack-card"))).forEach(block => {
      let ref = block[0]
      block.slice(1).forEach(a => { if (ref.nextElementSibling !== a) ref.after(a); ref = a })
    })
  },

  _ziehenAbbruch() {
    this._ziehenAufraeumen()
  },

  _ziehenAufraeumen() {
    const z = this._zieh
    if (!z) return
    window.removeEventListener("pointermove", z.bewegen)
    window.removeEventListener("pointerup", z.loslassen)
    window.removeEventListener("pointercancel", z.abbruch)
    window.removeEventListener("blur", z.abbruch)
    window.removeEventListener("keydown", z.taste, true)
    z.lage?.remove()
    delete z.card.dataset.ziehQuelle
    delete document.documentElement.dataset.kartenZiehen
    this._zieh = null
  }
}
