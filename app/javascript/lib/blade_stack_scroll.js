// #529 (Hans, 2026-06-06): Scroll-/Geometrie-Logik aus
// blade_stack_controller.js ausgelagert (Refactoring-Schritt 1). Reine
// sticky-aware Scroll-Mathematik auf Basis des Stack-Models
// (this.containerTarget, this.constructor.SPINE_STEP). Wird als Mixin auf
// das Controller-Prototype angewendet, damit `this` weiterhin den
// Stack-Controller meint. Reines Code-Move, KEIN Verhalten geändert —
// identisch zum bisherigen Inline-Code.
//
// Enthaltene Methoden:
//   scrollCardIntoView      — Card sticky-aware ins Viewport (next/prev/nearest)
//   _scrollLastIntoView     — letzte Card beim Reload rechts positionieren
//   _scrollLastIntoViewIfNeeded — Append-Fall: nur bewegen, wenn noetig (#1283)
//   _scrollCardIntoFocus    — Append-Fall: letzte Card vs. Card in der Mitte
//   scrollToAnchorInCard    — zu einem #anker in einer Card scrollen (+ disclosure)
//   _handleWheel            — Wheel/Shift-Wheel → horizontaler Card-Fokus-Schritt
//   _syncActiveCardToScroll — Mobile: nach scrollend die nächste Card aktiv setzen
//   _breiteVon              — Card-Breite für die Layout-Mathematik (#1851 R5)

// #1283 (Hans, 2026-08-06): Zielposition beim Anhaengen einer Card ans
// Stack-Ende. Reine Mathematik, damit sie ohne DOM pruefbar ist.
//
// [minScroll..maxScroll] ist der Bereich, in dem die letzte Card
// vollstaendig sichtbar ist: minScroll = rechtsbuendig am Container-Rand,
// maxScroll = direkt rechts vom Sticky-Stapel der Vorgaenger. Regel:
// innerhalb des Bereichs NICHTS tun, sonst auf die naehere Grenze
// klemmen — also so wenig bewegen wie noetig.
//
// Rueckgabe: `null` = die Card passt ueberhaupt nicht neben den
// Sticky-Stapel (stickyClamped), dann entscheidet die alte Logik.
export function appendScrollTarget({ cardX, cardW, clientWidth, idx, step, current }) {
  const minScroll = Math.max(0, cardX + cardW - clientWidth)
  const maxScroll = Math.max(0, cardX - idx * step)
  if (maxScroll < minScroll) return null
  // 1px Toleranz: Card-Breiten sind gebrochen (getBoundingClientRect),
  // ein Sub-Pixel-Rest ist kein Grund fuer einen sichtbaren Ruck.
  if (current >= minScroll - 1 && current <= maxScroll + 1) return current
  return current < minScroll ? minScroll : maxScroll
}

// #1851 R6 (Hans): „sollte die rechte Card bis auf den Spine zusammenklappen
// und die linke Card entsprechend den ganzen linken Bereich einnehmen."
//
// Die Zielwahl von scrollCardIntoView als reine Funktion — bisher stand sie
// inline und war damit nicht prüfbar, obwohl sie Hans' Anker-Spezifikation
// (#224 6f-3) trägt.
//
//   "next"    rechtsbündig (minScroll), aber nur wenn die Card nicht ohnehin
//             ganz zu sehen ist.
//   "prev"    linksbündig (maxScroll), gleiche Einschränkung.
//   "stufe"   IMMER minScroll. Das ist der Unterschied: Eine Stufe der
//             Vollbreiten-Rechnung ist eine Soll-Geometrie (links alles voll,
//             rechts nur Rücken), und die stimmt bei genau EINER Position.
//             „Die Card ist schon ganz sichtbar" reicht hier nicht — sichtbar
//             war in Hans' Fall die fokussierte Card, verdeckt war die breite
//             Card LINKS von ihr (um 151 px, weil der Stapel auf dem alten
//             Stand von 150,4 stehenblieb).
//   sonst     nearest (Spine-Klick): nur zurückholen, was aus dem Rahmen fällt.
export function scrollZiel({ direction, current, minScroll, maxScroll }) {
  if (direction === "stufe") return minScroll
  if (direction === "next") {
    return (current < minScroll || current > maxScroll) ? minScroll : current
  }
  if (direction === "prev") {
    return (current < minScroll || current > maxScroll) ? maxScroll : current
  }
  if (current > maxScroll) return maxScroll
  if (current < minScroll) return minScroll
  return current
}

export const BladeStackScrollMixin = {
  // #1851 R5 (Hans): „Können die Übergänge trotzdem als Animation laufen?"
  //
  // Während eine Breiten-Animation läuft, liefert getBoundingClientRect einen
  // Zwischenwert. Die Layout- und Scroll-Mathematik muss aber mit dem ZIEL
  // rechnen — sonst klebt der Stapel dort, wo die Card erst auf dem Weg war
  // (dieselbe Falle wie #601, die _setWidthInstant mit „Transition aus" löste).
  // Die animierende Card merkt ihr Ziel in `data-ziel-breite`
  // (_setWidthAnimiert); läuft keine Animation, steht dort nichts, und es
  // gilt die Messung.
  _breiteVon(card) {
    const ziel = parseFloat(card.dataset?.zielBreite)
    return Number.isFinite(ziel) ? ziel : card.getBoundingClientRect().width
  },

  scrollCardIntoView(card, idx, total, direction) {
    const allCards = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
    if (idx == null || total == null) {
      idx   = allCards.indexOf(card)
      total = allCards.length
      if (idx < 0) return
    }
    // #1167: der effektive Schritt kann bei vielen Cards kleiner sein als
    // SPINE_STEP — restickify merkt ihn sich in _stepEff.
    const step  = this._stepEff ?? this.constructor.SPINE_STEP
    const cw    = this.containerTarget.clientWidth
    // #224 (2026-05-19): Sticky-Positionierung macht `offsetLeft` und
    // `getBoundingClientRect()` unverlaesslich fuer "natuerliche
    // Scroll-Origin"-Berechnungen — die Card sitzt visuell ja gerade
    // sticky verschoben. Wir berechnen den natuerlichen Card-Anfang
    // im Content-Koordinatensystem durch kumulative Card-Breiten.
    // #1851 R5: _breiteVon statt direkt messen — läuft gerade eine
    // Breiten-Animation, zählt das Ziel, nicht der Zwischenwert.
    let cardX = 0
    for (let i = 0; i < idx; i++) cardX += this._breiteVon(allCards[i])
    const cardW      = this._breiteVon(card)
    // #1167 v2: die aeusserste rechte Card hat im rechten Stapel einen
    // vollen SPINE_STEP-Slot, nur die tieferen Plaetze nutzen stepEff.
    const rightPile  = idx >= total - 1
      ? 0
      : this.constructor.SPINE_STEP + (total - 2 - idx) * step
    const minScroll  = Math.max(0, cardX + cardW - cw + rightPile)
    const maxScroll  = Math.max(0, cardX - idx * step)
    const current   = this.containerTarget.scrollLeft
    // Anker-Regeln als reine Funktion (#1851 R6, oben).
    const target = scrollZiel({ direction, current, minScroll, maxScroll })
    if (target !== current) {
      this.containerTarget.scrollTo({ left: target, behavior: "smooth" })
    }
  },

  // #284 v3: sticky-aware Initial-Scroll fuer Reload. v2 nutzte
  // minScroll (cardX + cardW - cw) → Card-Right exakt am Container-
  // Rand, kein visueller Atemraum. v3 nutzt maxScroll (cardX -
  // idx*step), wenn der Bereich gueltig ist (= Card passt zwischen
  // Sticky-Block links und Container-Rechts): die Card sitzt dann
  // direkt rechts der Sticky-Spines mit reichlich Platz rechts.
  // Fallback minScroll, falls die Card zu breit ist (kann ohne
  // Sticky-Ueberlapp nicht voll dargestellt werden).
  _scrollLastIntoView(card) {
    const allCards = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
    const idx   = allCards.indexOf(card)
    const total = allCards.length
    if (idx < 0) return
    const step  = this._stepEff ?? this.constructor.SPINE_STEP  // #1167
    const cw    = this.containerTarget.clientWidth
    let cardX = 0
    for (let i = 0; i < idx; i++) cardX += this._breiteVon(allCards[i])
    const cardW     = this._breiteVon(card)
    const minScroll = Math.max(0, cardX + cardW - cw + (total - idx - 1) * step)
    const maxScroll = Math.max(0, cardX - idx * step)
    // Bereich [min..max] gueltig wenn maxScroll >= minScroll. Dann
    // bevorzugt maxScroll (Card direkt rechts vom Sticky-Block,
    // Atemraum rechts). Sonst minScroll (= so weit rechts wie
    // moeglich, Sticky-Block ueberlappt Card-Left).
    //
    // #281 follow-up v2 (Hans, 2026-05-24): wenn der natuerliche
    // Sticky-Stapel die letzte Card nicht ins Viewport laesst (= die
    // i*step-Reihe wird breiter als cw - cardWidth), bringt maxScroll
    // sie nur an die geclampten Sticky-Position, NICHT ans Viewport-
    // Ende. Stattdessen scrollen wir zum „rechten Maximum"
    // (scrollLeftMax), damit die Card am rechten Rand des Containers
    // sitzt und vollstaendig sichtbar ist. Erkannt am Verhaeltnis von
    // Sticky-Stapel-Breite zu Viewport.
    const stickyStackWidth = idx * step
    const stickyClamped    = idx === total - 1 && stickyStackWidth > Math.max(0, cw - cardW)
    let target
    if (stickyClamped) {
      // Ans NATUERLICHE Content-Ende: Card sitzt dann genau in cw-cardW
      // (= rechter Rand). #1091 v4: nicht scrollWidth - cw — das laege
      // wegen des stehenden Overscroll-Spacers mitten im Freiraum.
      target = this._naturalEndScroll()
    } else {
      // #1091 v4: maxScroll der LETZTEN Card ist die Voll-Regal-Position.
      // Vor dem stehenden Overscroll-Spacer hat der Browser diesen Wert
      // stillschweigend auf das Content-Ende geklemmt — jetzt gibt es
      // den Scrollraum wirklich, also selbst klemmen, sonst laedt die
      // Seite mitten in der Leere.
      target = Math.min(maxScroll >= minScroll ? maxScroll : minScroll, this._naturalEndScroll())
    }
    if (this.containerTarget.scrollLeft !== target) {
      this.containerTarget.scrollLeft = target
    }
  },

  // #1283 (Hans, 2026-08-06): Beim ANHAENGEN einer Card soll die
  // Stack-Position erhalten bleiben — angepasst wird nur, wenn die neue
  // Card sonst nicht ganz zu sehen waere. Bisher zog der Append-Pfad
  // ueber _scrollLastIntoView immer auf die Voll-Regal-Position: stand
  // der Stack rechts im Freiraum (Overscroll-Spacer, #1091), sprang er
  // beim Quickadd zurueck und fuellte den Platz komplett aus.
  //
  // Geometrie wie _scrollLastIntoView, Zielwahl aus appendScrollTarget.
  _scrollLastIntoViewIfNeeded(card) {
    const allCards = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
    const idx   = allCards.indexOf(card)
    if (idx < 0) return
    let cardX = 0
    for (let i = 0; i < idx; i++) cardX += this._breiteVon(allCards[i])
    const target = appendScrollTarget({
      cardX,
      cardW:       this._breiteVon(card),
      clientWidth: this.containerTarget.clientWidth,
      idx,
      step:        this._stepEff ?? this.constructor.SPINE_STEP,   // #1167
      current:     this.containerTarget.scrollLeft
    })
    // null = die Card passt nicht neben den Sticky-Stapel; dann gibt es
    // keine „schon ganz sichtbar"-Position und die alte Logik entscheidet.
    if (target === null) { this._scrollLastIntoView(card); return }
    if (this.containerTarget.scrollLeft !== target) {
      this.containerTarget.scrollLeft = target
    }
  },

  _scrollCardIntoFocus(card) {
    if (this.containerTarget.dataset.mobile === "true") {
      const left = card.offsetLeft - this.containerTarget.offsetLeft
      this.containerTarget.scrollTo({ left, behavior: "smooth" })
    } else {
      // #292: wenn's die letzte Card ist (typischer Append-Fall),
      // gleiche sticky-aware Scroll-Math wie der Reload-Pfad.
      // #1283: dabei die Position halten, solange die Card ohnehin
      // vollstaendig sichtbar ist (siehe _scrollLastIntoViewIfNeeded).
      // Bei Cards in der Mitte bleibt das alte "next"-Verhalten
      // (minScroll, rechtsbuendig).
      const cards = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
      if (cards[cards.length - 1] === card) {
        this._scrollLastIntoViewIfNeeded(card)
      } else {
        // #270 follow-up: scrollIntoView({inline:"end"}) beruecksichtigt
        // die sticky-Spines der Vorgaenger-Cards nicht — der neue Blade
        // landet rechtsbuendig, aber kann teilweise von den sticky-rights
        // der vorigen Cards verdeckt sein. scrollCardIntoView mit
        // direction "next" rechnet das ueber kumulative Card-Breiten +
        // SPINE_STEP raus.
        this.scrollCardIntoView(card, undefined, undefined, "next")
      }
    }
  },

  scrollToAnchorInCard(card, anchor) {
    // Kleinen Tick warten, bis horizontal-scroll & Layout stabil sind —
    // sonst ist `el.offsetTop` relativ zu einem noch-nicht-positionierten
    // Container falsch.
    requestAnimationFrame(() => {
      const el = card.querySelector(`[id="${CSS.escape(anchor)}"]`)
      if (!el) return
      // #218: wenn der Anchor selbst oder ein Vorfahr eine
      // `data-controller=disclosure`-Komponente ist und der Content
      // collapsed (versteckt), programmatisch ausklappen. Sonst landet
      // der Scroll auf einem zusammengeklappten Header, der Body
      // bleibt unsichtbar (Kommentar-Disclosure aus #143).
      let cursor = el
      while (cursor && cursor !== card) {
        const controllers = cursor.dataset?.controller || ""
        if (controllers.split(/\s+/).includes("disclosure")) {
          const ctrl = this.application?.getControllerForElementAndIdentifier(cursor, "disclosure")
          ctrl?.expand?.()
        }
        // #1604 (aus immoos #1566 R3): Liegt der Anker in einem verborgenen
        // Reiter (simple-tabs), diesen Reiter zeigen — auch bei einer schon
        // offenen Card, deren Reiter-Controller längst verbunden ist. Sonst
        // scrollte der Anker ins Unsichtbare.
        if (cursor.dataset?.simpleTabsTarget === "panel" && cursor.classList.contains("hidden")) {
          const tabsEl = cursor.parentElement?.closest("[data-controller~='simple-tabs']")
          const tabs = tabsEl && this.application?.getControllerForElementAndIdentifier(tabsEl, "simple-tabs")
          tabs?.zeige?.(cursor.dataset.name)
        }
        cursor = cursor.parentElement
      }
      // #1604 (aus immoos #1566 R4): Hier stand `el.scrollIntoView` — das
      // scrollt ALLE Vorfahren, auch den waagerechten Stack, und kennt die
      // gestapelten Spines nicht. Es überstimmte den Stack-eigenen
      // Fokus-Scroll; eine Card links im Stapel blieb verdeckt. Jetzt senkrecht
      // nur im Scroll-Bereich der Card, und die Card selbst holt der Stack
      // sticky-bewusst ins Bild.
      const scroller = card.querySelector(":scope > .overflow-y-auto")
      if (scroller && scroller.contains(el)) {
        const r = el.getBoundingClientRect()
        const s = scroller.getBoundingClientRect()
        const top = scroller.scrollTop + (r.top - s.top) - (s.height - r.height) / 2
        scroller.scrollTo({ top: Math.max(0, top), behavior: "smooth" })
      } else {
        el.scrollIntoView({ behavior: "smooth", block: "center", inline: "nearest" })
      }
      this._scrollCardIntoFocus?.(card)
      el.classList.add("anchor-flash")
      setTimeout(() => el.classList.remove("anchor-flash"), 1600)
    })
  },

  _handleWheel(event) {
    // #224 6f-4 v2: Auf Mobile uebernimmt der Browser den nativen
    // Snap-Scroll — kein Wheel-Hijack.
    if (this._mediaMobile?.matches) return
    // Vertikaler Standard-Scroll innerhalb einer Card (z.B. langer Body)
    // soll NICHT abgefangen werden — der User scrollt im Card-Inhalt
    // weiter. Daher: nur wenn deltaX dominant ist (oder Shift+Wheel —
    // klassisches Browser-Idiom fuer Horizontal-Scroll).
    const dx = event.shiftKey ? event.deltaY : event.deltaX
    if (Math.abs(dx) < 1) return
    if (Math.abs(dx) < Math.abs(event.deltaY) && !event.shiftKey) return

    event.preventDefault()
    const now = performance.now()
    if (now < this._wheelLockedUntil) return

    // #269/#271: Schwellwert + Lock kommen aus den User-Vorlieben
    // (Settings/Vorlieben → Wheel-Preset). Defaults entsprechen dem
    // bisherigen Verhalten.
    const THRESH = this.wheelThresholdValue || 20
    this._wheelAccumX += dx
    if (Math.abs(this._wheelAccumX) < THRESH) return

    const delta = this._wheelAccumX > 0 ? +1 : -1
    this._wheelAccumX = 0
    this._wheelLockedUntil = now + (this.wheelLockMsValue || 110)
    this.moveActive(delta)
  },

  _syncActiveCardToScroll() {
    if (!this._mediaMobile?.matches) return
    const container = this.containerTarget
    const containerRect = container.getBoundingClientRect()
    // Card, deren linke Kante am dichtesten am Container-Left liegt
    // (mit Toleranz fuer Spine-Breite, ~28px).
    let best = null
    let bestDist = Infinity
    container.querySelectorAll(".stack-card").forEach(card => {
      const rect = card.getBoundingClientRect()
      const dist = Math.abs(rect.left - containerRect.left)
      if (dist < bestDist) {
        best = card
        bestDist = dist
      }
    })
    // #1914: Der Scroll-Abgleich folgt der Ansicht, er navigiert nicht —
    // kein neuer Platzanspruch (siehe setActiveCard).
    if (best) this.setActiveCard(best, { platzFokus: false })
  }
}
