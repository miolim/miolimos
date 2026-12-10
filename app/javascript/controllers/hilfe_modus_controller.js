import { Controller } from "@hotwired/stimulus"
import { findeZiele, programmKarten, istHilfeKarte, sichtbar } from "lib/hilfe_ziele"
import { offenerReiter, hilfeSchluessel, hilfeBasis } from "lib/help_tab"

// #2847 (aus immoOS #2547 übernommen; Hans dort: „dass die Marker auch angezeigt werden, wenn die
// Hilfecard nicht geöffnet ist und dass dann bei Klick auf einen Marker die
// Hilfe-Card geöffnet und an die richtige Stelle gescrollt wird" — „Ok, bitte
// mit H bauen, den Rest wie vorgeschlagen").
//
// Taste H (nicht in einem Textfeld, ohne Zusatztaste) schaltet den Hilfe-Modus
// an; H oder Esc schaltet ihn ab. Im Modus leuchten in jeder Programm-Card die
// Stellen, von denen ihre Hilfe spricht — die Hilfe zum offenen Reiter, sonst
// die der Card (dieselbe Wahl wie das Fragezeichen, HelpCard.geltende). Ein
// einfacher Klick auf eine leuchtende Stelle öffnet die Hilfe rechts neben der
// Card und springt zur Stelle; ist sie schon offen, springt sie nur, und ein
// weiterer Klick geht zur nächsten Erwähnung.
//
// Stellen AUSSERHALB der Cards (Kopf- und Seitenleiste) leuchten nur, wenn eine
// Hilfe offen ist — ohne sie ist nicht klar, zu welcher Hilfe sie gehören.
//
// Umschalt bleibt damit, was es sonst ist: Umschalt+Klick öffnet das Menü (#1674).
export default class extends Controller {
  connect() {
    this._cache = new Map() // Card-Schlüssel → Promise({ key, marker })
    this._taste = (e) => this._aufTaste(e)
    this._klick = (e) => this._aufKlick(e)
    this._maus = (e) => { if (this._ziel(e)) { e.preventDefault(); e.stopPropagation() } }
    this._neu = () => this._spaeterNeu()
    document.addEventListener("keydown", this._taste, true)
    window.addEventListener("click", this._klick, true)
    window.addEventListener("mousedown", this._maus, true)
    // Reiterwechsel, neue oder geschlossene Cards: im Modus neu leuchten.
    document.addEventListener("simple-tabs:gewechselt", this._neu)
    document.addEventListener("turbo:frame-load", this._neu)
    document.addEventListener("turbo:before-stream-render", this._neu)
  }

  disconnect() {
    this.aus()
    document.removeEventListener("keydown", this._taste, true)
    window.removeEventListener("click", this._klick, true)
    window.removeEventListener("mousedown", this._maus, true)
    document.removeEventListener("simple-tabs:gewechselt", this._neu)
    document.removeEventListener("turbo:frame-load", this._neu)
    document.removeEventListener("turbo:before-stream-render", this._neu)
  }

  _aufTaste(e) {
    if (e.repeat || e.metaKey || e.ctrlKey || e.altKey) return
    if (this._inEingabe(e.target)) return
    if (e.key === "Escape" && this._an) { e.preventDefault(); this.aus(); return }
    if (e.key !== "h" && e.key !== "H") return
    if (e.shiftKey) return
    e.preventDefault()
    this._an ? this.aus() : this.an()
  }

  _inEingabe(el) {
    return !!el?.closest?.("input, textarea, select, [contenteditable=''], [contenteditable='true'], .cm-editor")
  }

  async an() {
    this._an = true
    this._cache.clear() // eine eben geänderte Hilfe zählt beim nächsten Einschalten
    document.documentElement.dataset.hilfeModus = "an"
    this._hinweis(window.t("hilfe.modus_an"))
    await this._leuchten()
  }

  aus() {
    this._an = false
    delete document.documentElement.dataset.hilfeModus
    this._loeschen()
    this._hinweisWeg()
  }

  _spaeterNeu() {
    if (!this._an) return
    clearTimeout(this._neuTimer)
    this._neuTimer = setTimeout(() => this._leuchten(), 250)
  }

  // Für jede Programm-Card die Marker ihrer Hilfe holen und dort leuchten.
  async _leuchten() {
    const lauf = (this._lauf = (this._lauf || 0) + 1)
    const ziele = new Map() // Element → { key, art, schluessel }
    const offen = this._offeneHilfen()

    await Promise.all(programmKarten().map(async (karte) => {
      const kartenSchluessel = this._kartenSchluessel(karte)
      if (!kartenSchluessel) return
      const daten = await this._marker(kartenSchluessel)
      if (!daten?.key) return
      daten.marker.forEach(({ art, schluessel, text }) => {
        findeZiele(art, schluessel, text || "", { karten: [karte], seite: false }).forEach((el) => {
          if (sichtbar(el) && !ziele.has(el)) ziele.set(el, { key: daten.key, art, schluessel })
        })
      })
    }))
    // Außerhalb der Cards nur zur offenen Hilfe.
    offen.forEach((hilfeKarte) => {
      const key = String(hilfeKarte.dataset.uuid).replace(/^help:/, "")
      hilfeKarte.querySelectorAll("[data-hilfe-schluessel]").forEach((m) => {
        const art = m.dataset.hilfeArt
        const schluessel = m.dataset.hilfeSchluessel
        findeZiele(art, schluessel, m.textContent.trim(), { karten: [], seite: true }).forEach((el) => {
          if (!el.closest("article.stack-card") && sichtbar(el) && !ziele.has(el)) ziele.set(el, { key, art, schluessel })
        })
      })
    })

    if (lauf !== this._lauf || !this._an) return
    this._loeschen()
    ziele.forEach((_, el) => el.classList.add("hilfe-rueckweg"))
    this._ziele = ziele
    if (!ziele.size) this._hinweis(window.t("hilfe.modus_leer"))
  }

  _loeschen() {
    this._ziele?.forEach((_, el) => el.classList.remove("hilfe-rueckweg"))
    this._ziele = null
  }

  // `task:63` → `task`; Personen-Card mit offenem Reiter `communication` →
  // `ki.communication` (dieselbe Wahl wie das Fragezeichen).
  _kartenSchluessel(karte) {
    const knopf = karte.querySelector('[data-controller~="help-link"]')
    const basis = knopf?.dataset?.helpLinkIdValue
    if (!basis) return null
    return hilfeSchluessel(hilfeBasis(basis), offenerReiter(karte))
  }

  _marker(kartenSchluessel) {
    if (!this._cache.has(kartenSchluessel)) {
      // #2847: Der Doppelpunkt der Listen-Arten (`list:tasks`) bleibt stehen —
      // kodiert (%3A) trifft die Route nicht (im Fork leuchteten Listen-Cards
      // deshalb nie). Mehr als [a-z0-9_:.] lässt HelpCard::KEY_RE nicht zu.
      const pfad = encodeURIComponent(kartenSchluessel).replace(/%3A/gi, ":")
      const p = fetch(`/help/${pfad}/marker`, { headers: { Accept: "application/json" } })
        .then((r) => (r.ok ? r.json() : null))
        .catch(() => null)
      this._cache.set(kartenSchluessel, p)
    }
    return this._cache.get(kartenSchluessel)
  }

  _offeneHilfen() {
    return [...document.querySelectorAll("article.stack-card")].filter(istHilfeKarte)
  }

  _ziel(e) {
    if (!this._an || !this._ziele || e.button !== 0 || e.shiftKey || e.metaKey || e.ctrlKey || e.altKey) return null
    let el = e.target?.closest?.(".hilfe-rueckweg")
    while (el && !this._ziele.has(el)) el = el.parentElement?.closest(".hilfe-rueckweg")
    return el
  }

  _aufKlick(e) {
    const el = this._ziel(e)
    if (!el) return
    e.preventDefault()
    e.stopImmediatePropagation()
    const { key, art, schluessel } = this._ziele.get(el)
    this._schritte = this._schritte || new WeakMap()
    const schritt = this._schritte.get(el) || 0
    this._schritte.set(el, schritt + 1)

    // Den Zeiger der offenen Hilfe direkt suchen: Es kann eine zweite, leere
    // Hülle mit derselben Card-Kennung im Stapel stehen (gemessen) — die erste
    // `article` mit der Kennung ist dann nicht die mit dem Text.
    const zeiger = [...document.querySelectorAll('[data-controller~="hilfe-zeiger"]')]
      .find((z) => z.closest("article.stack-card")?.dataset?.uuid === `help:${key}`)
    if (zeiger) {
      zeiger.dispatchEvent(new CustomEvent("hilfe:springe", { detail: { art, schluessel, schritt } }))
      return
    }
    // Hilfe öffnen: rechts neben der Card, aus der geklickt wurde — wie das
    // Fragezeichen (blade-link append). Den Sprung holt der hilfe-zeiger der
    // neuen Card ab, sobald sie verbunden ist.
    window.__hilfeSprung = { key, art, schluessel, schritt: 0 }
    const karte = el.closest("article.stack-card")
    const quelle = karte || document.querySelector("article.stack-card:last-of-type")
    const a = document.createElement("button")
    a.type = "button"
    a.hidden = true
    a.dataset.controller = "blade-link"
    a.dataset.bladeLinkKindValue = "help"
    a.dataset.bladeLinkIdValue = key
    a.dataset.action = "click->blade-link#append"
    ;(quelle || document.body).appendChild(a)
    requestAnimationFrame(() => { a.click(); setTimeout(() => a.remove(), 0) })
  }

  _hinweis(text) {
    if (!this._hinweisEl) {
      const d = document.createElement("div")
      d.dataset.hilfeModusHinweis = ""
      d.className = "fixed bottom-4 left-1/2 -translate-x-1/2 z-[60] bg-sky-700 text-white text-xs px-3 py-1.5 rounded-full shadow-lg pointer-events-none"
      document.body.appendChild(d)
      this._hinweisEl = d
    }
    this._hinweisEl.textContent = text
  }

  _hinweisWeg() {
    this._hinweisEl?.remove()
    this._hinweisEl = null
  }
}
