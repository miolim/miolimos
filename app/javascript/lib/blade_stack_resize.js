// #803 (aus #801 R5): Card-Resize (#163 Phase 6e: Breite pro Card-Kind, localStorage-persistiert, Drag-Handle + Doppelklick-Reset).
// Aus blade_stack_controller.js extrahiert — wird als Mixin aufs
// Prototype gemixt (Muster #378/#529), damit `this` weiterhin den
// Stack-Controller meint (Targets, Values, Helpers). Reines Code-Move.
//
// Enthaltene Methoden: aufRestbreite (#1851) · _isDesktop · _cardKind · _applySavedWidth · _setWidthInstant · _setWidthAnimiert (#1851 R5) · _setupResizeForCard · _startResize · _resizeMove · _resizeUp · _resetResize · _adoptWidthAsDefault

import { verteileFreienPlatz, MIN_BREITE } from "lib/stack_restbreite"

export const BladeStackResizeMixin = {
// #1851 (Hans): „Es soll möglich sein, Cards so zu öffnen, dass sie die ganze
// Fenster-Breite nutzen." Erster Schritt ist dieser Knopf: Er rechnet einmal
// aus, was im Stapel gerade frei ist, und setzt das als Breite.
//
// Danach ist es eine gewöhnliche Breite — der Zieh-Griff überschreibt sie, ein
// Doppelklick setzt sie zurück. `data-own-width` markiert sie nur so lange,
// dass das Neu-Layout des Stapels sie nicht gegen die Vorgabe der Kartenart
// tauscht (#1674).
// #1851 R1 (Hans): „Das Wechseln zwischen voller Breite und manueller
// Einstellung sollte über den Button in der Card möglich sein." Der Knopf ist
// damit kein einmaliger Griff mehr, sondern DER Schalter für die Einstellung —
// dieselbe, die in den Vorlieben als Häkchen steht. Beide zeigen immer
// dasselbe, weil beide am selben Wert hängen.
async aufRestbreite(event) {
  event?.preventDefault()
  const card = event?.currentTarget?.closest?.(".stack-card")
  if (!card || !this._isDesktop()) return   // nur Desktop, mobil ist ohnehin alles voll

  const kind = this._cardKind(card)
  const an   = !this.cardFullWidthValue.includes(kind)
  const neu  = an ? [ ...this.cardFullWidthValue, kind ]
                  : this.cardFullWidthValue.filter(k => k !== kind)

  if (!await this._merkeVolleBreite(neu)) {
    this._flashToast(window.t("js.blade_stack.width_default_failed"))
    return
  }
  this.cardFullWidthValue = neu

  // Eine von Hand gezogene Breite hätte sonst Vorrang und der Schalter bliebe
  // ohne Wirkung — beim Einschalten gibt die Card ihre eigene Breite ab.
  if (an) {
    delete card.dataset.ownWidth
    localStorage.removeItem(`blade.width.${kind}`)
  } else {
    // Beim Ausschalten zurück auf die Breite dieser Kartenart, gleitend. Das
    // Leeren bleibt als Fallback für Kartenarten ohne gepflegte Breite — dann
    // gilt die CSS-Breite, und dieser Randfall springt wie bisher.
    if (!this._applySavedWidth(card, { animiert: true })) {
      card.style.width    = ""
      card.style.maxWidth = ""
    }
  }
  // #1851 R5: Der Knopf ist eine Geste wie der Fokuswechsel — der Übergang
  // gleitet.
  this.restickify(null, { animiert: true })
},

// Die Einstellung liegt serverseitig (wie die Breiten), damit Knopf und
// Häkchen in den Vorlieben nie auseinanderlaufen.
async _merkeVolleBreite(arten) {
  const body = new URLSearchParams()
  if (arten.length === 0) body.append("preferences[card_full_width][]", "")
  arten.forEach(k => body.append("preferences[card_full_width][]", k))
  try {
    const resp = await fetch("/settings/preferences", {
      method: "PATCH",
      headers: {
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content,
        "Accept":       "application/json"
      },
      body
    })
    return resp.ok
  } catch {
    return false
  }
},

// #1851 Stufe 2: Vor jedem Neu-Layout bekommen die Cards, deren Kartenart auf
// „freien Platz nehmen" steht, den Rest, den die festen übrig lassen.
//
// Eine Card, deren Breite gerade von Hand gezogen wurde (`data-own-width`),
// bleibt außen vor — wer zieht, meint es so. Der Knopf setzt dieselbe Markierung
// und hat damit ebenfalls Vorrang, bis die Card neu geladen wird.
_verteileFreienPlatz(cards, { animiert = false } = {}) {
  if (!this._isDesktop()) return
  // Die Färbung läuft immer — sonst bliebe ein Knopf rot, nachdem die letzte
  // Kartenart abgewählt wurde.
  this._faerbeRestbreitenKnoepfe(cards)
  if (!this.cardFullWidthValue?.length) return

  const platzFokus = this._platzFokusVon(cards)

  const eintraege = cards.map(card => {
    // #1851 R5: Eine EINGEKLAPPTE Card ist 28 px breit, und zwar per
    // `!important` aus der Collapse-Regel — eine Breite hineinzuschreiben wäre
    // wirkungslos. Sie zählt deshalb als feste Card, auch wenn ihre Kartenart
    // auf volle Breite steht.
    const elastisch = this.cardFullWidthValue.includes(this._cardKind(card)) &&
                      !card.dataset.ownWidth &&
                      card.dataset.collapsed !== "true"
    return {
      fest:  elastisch ? null : Math.round(this._breiteVon(card)),
      boden: elastisch ? this._standardBreite(card) : 0,
      // #1851 R4/R5: Der Fokus ist der diskrete Zustand, an dem die Breite
      // hängt — Cards rechts von ihm zählen nur mit ihrem Rücken.
      //
      // #1914: Gemeint ist der PLATZANSPRUCH, nicht „gerade angeklickt".
      // Sonst verschob ein Klick in eine Card den ganzen Stapel, sobald
      // danach aus irgendeinem Grund neu gelayoutet wurde — ein Frame, der
      // in der Card nachlädt, genügte. Siehe setActiveCard.
      aktiv: card === platzFokus
    }
  })

  const ziele = verteileFreienPlatz({
    eintraege,
    container: this.containerTarget.clientWidth,
    spine: this.constructor.SPINE_STEP
  })
  ziele.forEach((px, i) => {
    // #1851: Die Markierung sagt der Fokusansicht, dass diese Card dort auf
    // volle Fensterbreite gehört — dort ist der „freie Platz" das ganze Fenster.
    if (px == null) delete cards[i].dataset.volleBreite
    else cards[i].dataset.volleBreite = "1"
    if (px == null) return
    if (Math.abs(px - this._breiteVon(cards[i])) <= 1) return
    if (animiert) this._setWidthAnimiert(cards[i], px)
    else this._setWidthInstant(cards[i], px)
  })
},

// #1851 R1 (Hans): „Wenn volle Breite aktiviert ist, sollte er dunkelrot sein,
// sonst normal schwarz." Der Knopf zeigt den Zustand der Einstellung — er
// steht in jeder Card, also wird er nach jedem Layout nachgezogen.
_faerbeRestbreitenKnoepfe(cards) {
  cards.forEach(card => {
    const knopf = card.querySelector('[data-ui-icon="karte_restbreite"]')
    if (!knopf) return
    const an = !!this.cardFullWidthValue?.includes(this._cardKind(card))
    knopf.classList.toggle("text-red-800", an)
    knopf.setAttribute("aria-pressed", an ? "true" : "false")
    // Der Knopf sagt, was ein Klick bewirkt — nicht nur, wo man gerade steht.
    const titel = window.t?.(an ? "js.blade_stack.volle_breite_an"
                                : "js.blade_stack.volle_breite_aus")
    if (titel) knopf.title = titel
  })
},

// Die Breite, die diese Kartenart ohne Zutun hätte: Vorliebe des Nutzers,
// sonst die absolute Untergrenze. (Der CSS-Standard steht in der Klasse und
// ist von hier nicht lesbar, ohne die Breite vorher zu leeren.)
_standardBreite(card) {
  const kind = this._cardKind(card)
  const rem  = this.cardWidthsValue?.[kind]
  if (!rem) return MIN_BREITE
  const remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
  return Math.round(rem * remPx)
},

// ─── #163 Phase 6e: Card-Resize ─────────────────────────────────────
//
// Pro Card-Kind eine Breite, persistiert in localStorage. Drag am
// 6px-Handle am rechten Card-Rand setzt die Breite per inline-style;
// Doppelklick = Reset auf Default. Mobile (< md) bekommt das Handle
// nicht — Hans's Spec: „6e nur fuer groessere Bildschirmaufloesungen".

_isDesktop() { return window.innerWidth >= 768 },
// #601: gemerkte Breite (localStorage blade.width.<kind> bzw. User-Pref)
// SOFORT auf eine frisch eingefügte Card anwenden — vorher kam sie erst
// verspätet (Layout-Pass), und _scrollCardIntoFocus rechnete mit der
// CSS-Default-Breite: die verbreiterte Card ragte rechts aus dem Fenster.
// #1851 R5: `animiert` nur für Gesten, die einen sichtbaren Übergang haben
// (der Knopf in der Card). Der Standard bleibt instant — für eine frisch
// eingefügte Card ist genau das der Sinn der Methode (#601).
//
// Rückgabe: Ist die Breite dieser Card versorgt? `false` nur, wenn weder eine
// gemerkte noch eine eingestellte Breite existiert — dann entscheidet der
// Aufrufer, was gilt. Mobile und `data-own-width` sind versorgt (CSS bzw. die
// Card selbst), da ist nichts zu tun.
_applySavedWidth(card, { animiert = false } = {}) {
  if (this._mediaMobile?.matches) return true
  // #1674 (aus immoOS #1473 uebernommen, Hans dort): „Das Refresh sollte nur die
  // Inhalte aktualisieren, nicht die Card-Breite zuruecksetzen." Eine Card, die
  // ihre Breite SELBST fuehrt (`data-own-width`), bekommt vom Stack keine
  // hineingeschrieben — sonst gewinnt, wer zufaellig zuletzt schreibt. Gleiche
  // Regel wie im Mobile-Pfad (#1290).
  if (card.dataset.ownWidth) return true
  const kind  = this._cardKind(card)
  const saved = parseInt(localStorage.getItem(`blade.width.${kind}`), 10)
  const remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
  const setzen = (px) => animiert ? this._setWidthAnimiert(card, px)
                                  : this._setWidthInstant(card, px)
  if (Number.isFinite(saved) && saved >= 280) {
    setzen(saved)
    return true
  }
  if (this.cardWidthsValue && this.cardWidthsValue[kind]) {
    const px = Math.round(this.cardWidthsValue[kind] * remPx)
    if (px >= 280) { setzen(px); return true }
  }
  return false
},

// #601 v2 (Hans-Repro Topicprops): .stack-card hat eine width-Transition
// (220ms, für Smooth-Close/Resize). Die ließ die frisch gesetzte Breite
// ANIMIEREN — die Scroll-Berechnung im nächsten Frame maß noch die
// Default-Breite und positionierte die Card zu weit links (Teil ragte
// rechts raus). Für die Initial-Breite einer frisch eingefügten Card
// die Transition einmalig aussetzen: Breite steht sofort, der Scroll
// rechnet richtig. Gilt für ALLE Blade-Typen (zentraler Pfad).
_setWidthInstant(card, px) {
  if (card._restbreiteNachlauf) card._restbreiteNachlauf()   // #1851 R5
  card.style.transition = "none"
  card.style.width      = `${px}px`
  card.style.maxWidth   = "none"
  card.getBoundingClientRect()   // Reflow erzwingen — Breite gilt JETZT
  requestAnimationFrame(() => { card.style.transition = "" })
},

// #1851 R5 (Hans): „Können die Übergänge trotzdem als Animation laufen? Im
// Moment ist der Wechsel … ein Sprung."
//
// Die Card-Klasse hat seit #224 eine width-Transition (220 ms) für das
// Einklappen. _setWidthInstant schaltet sie bewusst ab, weil die
// Scroll-Rechnung im nächsten Frame sonst einen Zwischenwert misst und die
// Card falsch positioniert (#601). Hier bleibt sie an — dafür merkt sich die
// Card ihr ZIEL, und die Layout-Mathematik liest das Ziel statt der Messung
// (siehe _breiteVon). Nach dem Lauf fällt die Marke weg, und ein letztes
// restickify zieht Freiraum und Überstand auf den Endstand nach.
//
// Gleiches Muster wie der Collapse-Abschluss (#277): transitionend plus
// Zeitnetz, weil transitionend ausbleibt, wenn der Wert sich nicht ändert
// oder die Card zwischendurch verschwindet.
_setWidthAnimiert(card, px) {
  // Ein noch laufender Nachlauf gehört zur alten Zielbreite.
  if (card._restbreiteNachlauf) card._restbreiteNachlauf()
  card.dataset.zielBreite = String(px)
  card.style.width    = `${px}px`
  card.style.maxWidth = "none"
  // Solange das läuft, schweigt der Breiten-Beobachter (siehe connect) —
  // sonst rechnete er das Layout in jedem Frame neu durch.
  this._breitenAnimationen = (this._breitenAnimationen || 0) + 1

  let zeitnetz = null
  // `transitionend` bubbelt — ohne die Ziel-Prüfung beendete die
  // width-Transition eines Kindes den Nachlauf zu früh.
  const aufTransition = (e) => {
    if (e.target === card && e.propertyName === "width") abschliessen()
  }
  const abmelden = () => {
    card.removeEventListener("transitionend", aufTransition)
    if (zeitnetz) clearTimeout(zeitnetz)
    card._restbreiteNachlauf = null
    this._breitenAnimationen = Math.max(0, (this._breitenAnimationen || 0) - 1)
  }
  const abschliessen = () => {
    abmelden()
    delete card.dataset.zielBreite
    this.restickify()
  }
  card.addEventListener("transitionend", aufTransition)
  zeitnetz = setTimeout(abschliessen, 320)
  // Wer die Breite vor dem Ende neu setzt, räumt die alte Marke selbst ab —
  // ohne restickify, denn der Aufrufer legt ja gerade einen neuen Stand an.
  card._restbreiteNachlauf = () => { abmelden(); delete card.dataset.zielBreite }
},

// #1914 Nachtrag (gemeldet von schuliq_builder): Welche Card hat den
// Platzanspruch — auch wenn ihr Element inzwischen ersetzt wurde?
//
// Das Element allein genügt nicht. `refreshCard` tauscht eine Card gegen
// frisches Markup (`old.replaceWith`), und danach zeigt der gemerkte Anspruch
// auf einen Knoten, der nicht mehr im Stapel hängt. Der Rückfall auf
// „die angeklickte Card" machte dann genau den Fehler wieder, den #1914
// behoben hat: In schuliq wird die Szenario-Card nach jeder Wahl
// aufgefrischt, und der Stapel versprang erneut (960 → 1154).
//
// Deshalb drei Stufen:
//   1. Das gemerkte Element, wenn es noch im Stapel steht.
//   2. Sonst die Card mit derselben UUID — sofern sie EINDEUTIG ist. Damit
//      übersteht der Anspruch jede Ersetzung, ohne dass die ersetzende Stelle
//      ihn kennen muss. Das sind heute sechs Stellen in vier Dateien
//      (refreshCard, Inhalts-Tausch, Bearbeiten-Umschalter, Reiterwechsel,
//      Zeit-Bearbeitung, Absatz-Aktionen) — sie alle einzeln zu bedienen wäre
//      dieselbe Fehlerklasse wie die doppelte Routing-Tabelle aus #563.
//   3. Sonst die angeklickte Card. Dann ist der Anspruch wirklich weg (Card
//      geschlossen), und irgendwer muss ihn haben.
//
// Mehrfach geöffnete Instanzen derselben UUID (#320) sind in Stufe 2 bewusst
// ausgenommen: Dort wäre nicht entscheidbar, welche gemeint ist.
// #1914 Nachtrag: Wird eine Card gegen frisches Markup getauscht, geht der
// Platzanspruch mit — dieselbe Vererbung wie beim aktiven Zustand. Das deckt
// den Fall sofort und lesbar ab; _platzFokusVon fängt darüber hinaus jede
// Stelle, die diese Zeile nicht kennt.
_platzFokusErben(alt, neu) {
  if (this._platzFokus === alt) this._platzFokus = neu
},

_platzFokusVon(cards) {
  if (this._platzFokus && cards.includes(this._platzFokus)) return this._platzFokus

  if (this._platzFokusUuid) {
    const gleiche = cards.filter(c => c.dataset.uuid === this._platzFokusUuid)
    if (gleiche.length === 1) {
      this._platzFokus = gleiche[0]
      return gleiche[0]
    }
  }
  return cards.find(c => c.dataset.active === "true")
},

// _breiteVon (#1851 R5) steht im Scroll-Mixin — dort wird es gelesen.

_cardKind(card) {
  const uuid = card.dataset.uuid || ""
  // Per-Listen-Blade-Typ separat speichern (list:tasks anders breit als
  // list:topic), Detail-Cards pro Type-Praefix gemeinsam (task/topic/...).
  // #357 / #343: zusammengesetzte Praefixe expliziert mappen, damit sie
  // in den Preferences als eigene Kinds erscheinen.
  if (uuid.startsWith("render:topic:")) return "topic_render"
  if (uuid.startsWith("refs:ki:"))      return "ki_refs"
  if (uuid.startsWith("refs:topic:"))   return "topic_refs"
  // #484 (Hans, 2026-06-03): Topic-Blade pro Reiter/Topic NICHT eigene
  // Breite. Das uuid traegt Slug + Tab (`list:topic:<slug>[:<tab>]`),
  // wodurch jede Reiter/Topic-Kombi einen eigenen Breiten-Key bekam und
  // die Breite beim Tab-Wechsel/aus der Mutter-Liste „erbte". Auf einen
  // stabilen Kind kollabieren -> einheitliche Topic-Blade-Breite.
  if (uuid.startsWith("list:topic:"))   return "list:topic"
  if (uuid.startsWith("list:"))         return uuid
  if (uuid.includes(":"))               return uuid.split(":")[0]
  return "ki"  // Knowledge-Items kommen als pure UUID daher.
},

_setupResizeForCard(card) {
  if (!this._isDesktop()) return
  if (card.querySelector(":scope > .blade-resize-handle")) return

  // Gespeicherte Breite restoren — Reihenfolge:
  //   1. localStorage (= zuletzt per Resize-Handle eingestellt)
  //   2. User-Pref aus cardWidthsValue (Settings/Vorlieben) in rem → px
  //   3. CSS-Default (im Partial via Tailwind w-[…rem])
  //
  // #1674 (aus immoOS #1473 uebernommen): Ausser die Card fuehrt ihre Breite
  // selbst. Diese Methode laeuft beim Refresh aus dem MutationObserver — also
  // NACH dem Stimulus-Connect der frischen Card. Sie schriebe damit als LETZTE
  // und ueberschriebe die gerade gesetzte Breite. Das Handle bekommt die Card
  // trotzdem.
  if (!card.dataset.ownWidth) {
    const kind  = this._cardKind(card)
    const saved = parseInt(localStorage.getItem(`blade.width.${kind}`), 10)
    if (Number.isFinite(saved) && saved >= 280) {
      card.style.width    = `${saved}px`
      card.style.maxWidth = "none"
    } else if (this.cardWidthsValue && this.cardWidthsValue[kind]) {
      // rem → px via getComputedStyle (1rem = root font-size)
      const remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
      const px    = Math.round(this.cardWidthsValue[kind] * remPx)
      if (px >= 280) {
        card.style.width    = `${px}px`
        card.style.maxWidth = "none"
      }
    }
  }

  // Handle injecten.
  const handle = document.createElement("div")
  handle.className = "blade-resize-handle"
  handle.title     = window.t("js.blade_stack.resize_handle_title")
  handle.addEventListener("pointerdown", (e) => this._startResize(e, card))
  // #1152: STRG-Doppelklick (Mac: Cmd) uebernimmt die aktuelle Breite als
  // neue Standard-Breite; normaler Doppelklick setzt auf den Standard zurueck.
  handle.addEventListener("dblclick", (e) => {
    if (e.ctrlKey || e.metaKey) this._adoptWidthAsDefault(card)
    else this._resetResize(card)
  })
  card.appendChild(handle)
},

_startResize(event, card) {
  event.preventDefault()
  event.stopPropagation()
  const rect = card.getBoundingClientRect()
  this._resizeState = {
    card,
    lastX: event.clientX,
    width: rect.width,
    kind: this._cardKind(card)
  }
  document.body.style.cursor    = "col-resize"
  document.body.style.userSelect = "none"
  this._onResizeMove = (e) => this._resizeMove(e)
  this._onResizeUp   = (e) => this._resizeUp(e)
  window.addEventListener("pointermove", this._onResizeMove)
  window.addEventListener("pointerup",   this._onResizeUp)
},

// #1154: Mit gedrueckter STRG-Taste (Mac: Cmd) invertiert die Mausbewegung —
// nach links ziehen macht die Card BREITER. Noetig fuer die aeusserst rechte
// Card, wo rechts vom Handle kein Platz mehr ist. Inkrementell akkumuliert
// (statt Abstand zum Startpunkt), damit STRG mitten im Zug gedrueckt/
// losgelassen werden kann, ohne dass die Breite springt.
_resizeMove(event) {
  const s = this._resizeState
  if (!s) return
  const dx = event.clientX - s.lastX
  s.lastX  = event.clientX
  s.width += (event.ctrlKey || event.metaKey) ? -dx : dx
  const maxWidth = window.innerWidth - 80
  const newWidth = Math.max(280, Math.min(maxWidth, s.width))
  s.card.style.width    = `${newWidth}px`
  s.card.style.maxWidth = "none"
},

_resizeUp(_event) {
  const s = this._resizeState
  if (!s) return
  const finalWidth = Math.round(s.card.getBoundingClientRect().width)
  localStorage.setItem(`blade.width.${s.kind}`, String(finalWidth))
  this._resizeState           = null
  document.body.style.cursor   = ""
  document.body.style.userSelect = ""
  window.removeEventListener("pointermove", this._onResizeMove)
  window.removeEventListener("pointerup",   this._onResizeUp)
  this.restickify()
},

_resetResize(card) {
  const kind = this._cardKind(card)
  localStorage.removeItem(`blade.width.${kind}`)
  card.style.width    = ""
  card.style.maxWidth = ""
  // #1152: „Standardeinstellung" ist die User-Pref (Settings → Vorlieben,
  // bzw. per STRG-Doppelklick uebernommen), erst danach der CSS-Default.
  if (this.cardWidthsValue && this.cardWidthsValue[kind]) {
    const remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
    const px    = Math.round(this.cardWidthsValue[kind] * remPx)
    if (px >= 280) this._setWidthInstant(card, px)
  }
  this.restickify()
},

// #1152: STRG-Doppelklick auf das Handle — die aktuelle Breite dieser Card
// wird die neue Standard-Breite ihres Kinds: serverseitig in der User-Pref
// card_widths gespeichert (in rem, wie in Settings → Vorlieben editierbar).
// Der localStorage-Override wird geloescht — Standard und aktuelle Breite
// sind jetzt identisch, und der Doppelklick-Reset landet kuenftig hier.
async _adoptWidthAsDefault(card) {
  const kind  = this._cardKind(card)
  const remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
  const rem   = Math.round(card.getBoundingClientRect().width / remPx)
  const body  = new URLSearchParams()
  body.append(`preferences[card_widths][${kind}]`, String(rem))
  let ok = false
  try {
    const resp = await fetch("/settings/preferences", {
      method: "PATCH",
      headers: {
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content,
        "Accept":       "application/json"
      },
      body
    })
    ok = resp.ok
  } catch { /* Netzfehler → Toast unten */ }
  if (!ok) {
    this._flashToast(window.t("js.blade_stack.width_default_failed"))
    return
  }
  this.cardWidthsValue = { ...this.cardWidthsValue, [kind]: rem }
  localStorage.removeItem(`blade.width.${kind}`)
  this._setWidthInstant(card, Math.round(rem * remPx))
  this._flashToast(window.t("js.blade_stack.width_default_saved"))
}
}
