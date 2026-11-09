import { Controller } from "@hotwired/stimulus"
import { stackVorhanden } from "lib/blade_stack_present"

// Debounces the search input and submits the enclosing form
// (which is a Turbo Frame that lands in #search_results).
export default class extends Controller {
  static targets = ["input"]

  connect() {
    this.timeout = null
    // #280 follow-up: Auf Stack-Seiten verhindert blade-link das normale
    // Browser-Navigieren — d.h. ohne Turbo-Nav blieb der Suchergebnis-
    // Frame mit den alten Treffern stehen. Wir hoeren auf das gleiche
    // Append-Event und leeren Input + Ergebnis-Dropdown.
    this._onAppend = () => this.clear()
    window.addEventListener("blade-stack:append", this._onAppend)

    // #1937 (Hans): „bleibt die Ergebnisliste des Feldes stehen und kann nicht
    // ausgeblendet werden." Im Browser nachgemessen, Zeitstempel aus dem Lauf:
    //
    //   6931  Anfrage /search?q=Vorgeschlagen   ← noch unterwegs
    //   7247  blade-stack:append  → clear()     ← Enter raeumt auf
    //   7321  turbo:frame-load (25 267 Zeichen) ← Antwort kommt DANACH
    //
    // Das Feld war hinterher leer, die Card offen — und die Liste trotzdem
    // gemalt, weil die Antwort 74 ms zu spaet eintraf. Danach raeumt sie
    // niemand mehr: `clear` haengt nur am Anhaengen und am Tippen.
    //
    // Die Regel dagegen ist einfacher als ein Abbruch der laufenden Anfrage
    // (den Turbo fuer Frames auch nicht hergibt): Die Vorschlagsliste gehoert
    // zu einer nicht-leeren Eingabe. Ist das Feld leer, gibt es nichts
    // vorzuschlagen — egal, wann die Antwort eintrifft.
    this._onFrameLoad = (event) => {
      if (event.target?.id !== "search_results") return
      if (this._suchbegriff() === "") this.verbergen()
    }
    document.addEventListener("turbo:frame-load", this._onFrameLoad)

    // Und ein Weg, sie von Hand zu schliessen: ein Klick daneben. (Escape
    // haengt als Action am Feld, siehe shared/_topbar.)
    this._onAussenklick = (event) => {
      if (!this._listeOffen()) return
      const frame = document.getElementById("search_results")
      if (frame.contains(event.target) || this.element.contains(event.target)) return
      this.verbergen()
    }
    document.addEventListener("pointerdown", this._onAussenklick, true)
    // #2296: Marke für Tests — erst wenn die Hörer hängen, darf getippt werden.
    // Vorher feuerten Browsertests Ereignisse, bevor connect() gelaufen war.
    this.element.dataset.suchBereit = "1"
  }

  disconnect() {
    if (this._onAppend) window.removeEventListener("blade-stack:append", this._onAppend)
    if (this._onFrameLoad) document.removeEventListener("turbo:frame-load", this._onFrameLoad)
    if (this._onAussenklick) document.removeEventListener("pointerdown", this._onAussenklick, true)
  }

  _suchbegriff() {
    return this.hasInputTarget ? this.inputTarget.value.trim() : ""
  }

  _listeOffen() {
    const frame = document.getElementById("search_results")
    return !!frame && frame.innerHTML.trim() !== ""
  }

  // Escape schliesst NUR die Liste; der Suchtext bleibt stehen, damit man
  // weitertippen kann. Ist nichts offen, gehoert Escape dem Stapel (Card
  // schliessen) — deshalb nur dann abfangen, wenn wirklich etwas offen ist.
  schliessen(event) {
    if (!this._listeOffen()) return
    event.preventDefault()
    event.stopPropagation()
    this.verbergen()
  }

  // Liste weg, Eingabe bleibt. Ein noch laufender Tipp-Timer wird mitgenommen,
  // sonst oeffnete er sie gleich wieder.
  verbergen() {
    clearTimeout(this.timeout)
    const frame = document.getElementById("search_results")
    if (frame) frame.innerHTML = ""
  }

  submit() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => {
      this.element.closest("form").requestSubmit()
    }, 150)
  }

  // #1321 (Hans, 2026-08-07): Enter im Suchfeld öffnet die vollständige
  // Ergebnis-Card, statt das Dropdown noch einmal zu submitten. Auf einer
  // Stack-Seite haengt sie sich an den aktuellen Stack; sonst bauen wir den
  // Stack auf dem Dashboard auf (gleiche Fallback-Logik wie blade-link).
  // Das Leeren des Felds erledigt der blade-stack:append-Listener oben.
  openAll(event) {
    const q = this.hasInputTarget ? this.inputTarget.value.trim() : ""
    if (q.length < 2) return
    event.preventDefault()
    clearTimeout(this.timeout)
    const payload = this.constructor.payloadFor(q)
    if (stackVorhanden()) {   // #1496 (aus immoos #1302)
      window.dispatchEvent(new CustomEvent("blade-stack:append", {
        detail: { kind: "search_list", id: payload }
      }))
    } else {
      const stack = encodeURIComponent(`list:dashboard,list:search:${payload}`)
      const url   = `/dashboard?stack=${stack}`
      if (window.Turbo) window.Turbo.visit(url); else window.location.href = url
    }
  }

  // base64url(suchbegriff), ohne Padding — muss zeichengleich zu
  // SearchQuery.encode_payload (Ruby) sein, sonst findet der Server die
  // Stack-Id nicht wieder. btoa kann nur Latin-1, deshalb der Umweg ueber
  // die UTF-8-Bytes (Umlaute!).
  static payloadFor(text) {
    const bytes = new TextEncoder().encode(text)
    let binary = ""
    bytes.forEach(b => { binary += String.fromCharCode(b) })
    return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
  }

  clear() {
    if (this.hasInputTarget) this.inputTarget.value = ""
    this.verbergen()
  }
}
