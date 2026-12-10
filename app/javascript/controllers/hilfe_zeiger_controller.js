import { Controller } from "@hotwired/stimulus"
import { findeZiele, programmKarten, reiterOeffnen, aufklappen } from "lib/hilfe_ziele"

// immoOS #1658 R11 (Hans): „Können die Marker im Hilfetext als Highlighter
// funktionieren? Wenn man sie im Ansichts-Modus anklickt, werden sie in der
// geöffneten Card gehighlighted."
//
// Ein Klick auf eine Beschriftung oder ein Symbol im Hilfetext sucht das
// gemeinte Element in den offenen Karten und hebt es kurz hervor. Gesucht wird
// in dieser Reihenfolge (lib/hilfe_ziele):
//   :ui:      → das registrierte Bedienelement (data-ui-icon)
//   :icon:    → das Symbol (data-icon)
//   :bereich: → die Überschrift mit diesem Schlüssel (data-i18n-key)
//   sonst     → ein Element, dessen sichtbarer Text die Beschriftung IST
//
// Gesucht wird in den Karten NEBEN der Hilfe — in ihr selbst steht das Wort ja
// schon.
//
// Die Rückrichtung (Card → Hilfe) war das Leuchten bei gehaltener
// Umschalttaste (#1720, aus immoOS #1716). #2847 (aus immoOS #2547 übernommen;
// Hans dort: „Nee, a) müssen wir anders lösen"): Umschalt+Klick ist das
// Öffnen-Menü (#1674). Sie liegt jetzt im Hilfe-Modus auf der Taste H
// (hilfe-modus-Controller), der auch ohne offene Hilfe-Card arbeitet.
export default class extends Controller {
  static values = { dauer: { type: Number, default: 2500 } }

  zeigen(event) {
    const marker = event.target.closest("[data-hilfe-schluessel]")
    if (!marker) return

    event.preventDefault()
    const ziele = findeZiele(marker.dataset.hilfeArt, marker.dataset.hilfeSchluessel, marker.textContent.trim())
    if (!ziele.length) {
      // #1658 R14 (Hans: „hebt gar nicht hervor"): Steht die Hilfe ALLEIN, gibt
      // es nichts zu zeigen — eine fehlende Card daneben, keine Fehlfunktion.
      this._melden(programmKarten().length === 0
        ? window.t("hilfe.zeiger_allein")
        : window.t("hilfe.nicht_sichtbar"))
      return
    }

    // #1658 R12 (Hans): „Die Hervorhebung … wieder entfernen." Erst alles
    // aufräumen, dann markieren — und der Timer räumt ebenfalls alles ab.
    this._aufraeumen()
    // #1658 R16: den Reiter öffnen, in dem die Stelle liegt. #2847 (aus immoOS
    // #1713): in JEDER passenden Card; gescrollt wird zur rechtesten.
    ziele.forEach((ziel) => {
      reiterOeffnen(ziel)
      aufklappen(ziel)
      ziel.classList.add("hilfe-gezeigt")
    })
    ziele.at(-1).scrollIntoView({ block: "center", behavior: "smooth" })
    clearTimeout(this._timer)
    this._timer = setTimeout(() => this._aufraeumen(), this.dauerValue)
  }

  // #2847 (aus immoOS #2547): Der Hilfe-Modus bittet die (eben geöffnete) Hilfe, zu einer Stelle
  // zu springen. Wartet ein Sprung, sobald diese Card da ist, wird er ausgeführt.
  connect() {
    this._sprung = (e) => this.springe(e.detail || {})
    this.element.addEventListener("hilfe:springe", this._sprung)
    const wartend = window.__hilfeSprung
    if (wartend && this.element.closest("article.stack-card")?.dataset?.uuid === `help:${wartend.key}`) {
      window.__hilfeSprung = null
      requestAnimationFrame(() => this.springe(wartend))
    }
  }

  disconnect() {
    clearTimeout(this._timer)
    this._aufraeumen()
    this.element.removeEventListener("hilfe:springe", this._sprung)
  }

  // Zur n-ten Erwähnung des Markers (art, schluessel) im Hilfetext; ein
  // weiterer Klick auf dasselbe Ziel springt zur nächsten.
  springe({ art, schluessel, schritt = 0 }) {
    const sicher = window.CSS?.escape ? CSS.escape(schluessel || "") : schluessel
    // In der ganzen Hilfe-Card: Sie hat zwei Bereiche (Notiz, Programmtext),
    // jeder mit eigenem Zeiger — die Erwähnungen zählen über beide.
    const wurzel = this.element.closest("article.stack-card") || this.element
    const stellen = [...wurzel.querySelectorAll(`[data-hilfe-art="${art}"][data-hilfe-schluessel="${sicher}"]`)]
    if (!stellen.length) return false

    this._aufraeumen()
    const stelle = stellen[schritt % stellen.length]
    stelle.scrollIntoView({ block: "center", behavior: "smooth" })
    stelle.classList.add("hilfe-gezeigt")
    clearTimeout(this._timer)
    this._timer = setTimeout(() => this._aufraeumen(), this.dauerValue)
    return true
  }

  _aufraeumen() {
    document.querySelectorAll(".hilfe-gezeigt").forEach((el) => el.classList.remove("hilfe-gezeigt"))
  }

  // Kurze Meldung im Toast-Stapel — dasselbe Muster wie im Beschriftungs-Modus.
  _melden(text) {
    const stapel = document.getElementById("toast_stack")
    if (!stapel) return

    const div = document.createElement("div")
    div.setAttribute("data-controller", "toast")
    div.setAttribute("data-action", "mouseenter->toast#pause mouseleave->toast#resume")
    div.className = "flex items-center gap-3 bg-slate-900 text-white text-sm px-3 py-2 rounded shadow-lg"
    const span = document.createElement("span")
    span.className = "flex-1 min-w-0"
    span.textContent = text
    div.appendChild(span)
    stapel.appendChild(div)
  }
}
