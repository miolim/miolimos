import { Controller } from "@hotwired/stimulus"
import { stackVorhanden } from "lib/blade_stack_present"
import { stackLage, gueltigerBereich, bereichText, suchPayload, naechsterBereich } from "lib/such_bereich"
import { markiere, markeLoeschen } from "lib/such_marke"

// Debounces the search input and submits the enclosing form
// (which is a Turbo Frame that lands in #search_results).
export default class extends Controller {
  static targets = ["input"]

  connect() {
    this.timeout = null
    // #2491: Bereich der Suche. Jede neue Suche beginnt bei „alles“ — ein
    // gemerkter engerer Bereich sähe später aus wie „gibt es nicht“.
    this.bereich = "alles"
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
      this._markeZeigen()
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

    // #2491: Die Bereichs-Knöpfe und die Trefferzeilen stehen im Ergebnis-
    // Frame bzw. in der Ergebnis-Card, also außerhalb dieses Controllers
    // (er hängt am Eingabefeld) — deshalb hier am Dokument.
    this._onKlick = (event) => {
      const knopf = event.target.closest?.("[data-such-bereich]")
      if (knopf) {
        event.preventDefault()
        this._bereichSetzen(knopf.dataset.suchBereich)
        return
      }
      const treffer = event.target.closest?.("[data-such-treffer]")
      // Antworten rollt der Stack selbst zu ihrem Anker — dann nicht dagegen rollen.
      if (treffer) {
        this._fundstelleZeigen(treffer.dataset.suchKarte, treffer.dataset.suchTreffer,
          !treffer.dataset.bladeLinkAnchorValue)
      }
    }
    // In der Fangphase: blade-link hält den Klick auf eine Trefferzeile an
    // (stopPropagation), am Dokument käme er sonst nie an.
    document.addEventListener("click", this._onKlick, true)
    // Escape nimmt die Hervorhebung wieder weg.
    this._onEscape = (event) => { if (event.key === "Escape") markeLoeschen() }
    document.addEventListener("keydown", this._onEscape)
    // #2296: Marke für Tests — erst wenn die Hörer hängen, darf getippt werden.
    // Vorher feuerten Browsertests Ereignisse, bevor connect() gelaufen war.
    this.element.dataset.suchBereit = "1"
  }

  disconnect() {
    if (this._onAppend) window.removeEventListener("blade-stack:append", this._onAppend)
    if (this._onFrameLoad) document.removeEventListener("turbo:frame-load", this._onFrameLoad)
    if (this._onAussenklick) document.removeEventListener("pointerdown", this._onAussenklick, true)
    if (this._onKlick) document.removeEventListener("click", this._onKlick, true)
    if (this._onEscape) document.removeEventListener("keydown", this._onEscape)
    clearTimeout(this._markeTimer)
  }

  // ── Bereich (#2491) ─────────────────────────────────────────────────

  // Was der Stack gerade hergibt: Projekt (erste Card) und Einzel-Cards.
  _lage() {
    const cards = Array.from(document.querySelectorAll("article.stack-card[data-uuid]"))
    return stackLage(cards.map((c) => c.dataset.uuid))
  }

  _feld(name) {
    return this.element.closest("form")?.querySelector(`[data-such-feld="${name}"]`) || null
  }

  // Vor jedem Abschicken: die drei Formularfelder aus dem Stack füllen. Ein
  // gewählter Bereich, den der Stack nicht mehr hergibt, fällt auf „alles“.
  _felderFuellen() {
    const lage = this._lage()
    this.bereich = gueltigerBereich(this.bereich, lage)
    const setze = (name, wert) => { const f = this._feld(name); if (f) f.value = wert }
    setze("bereich", this.bereich)
    setze("projekt", lage.projekt)
    setze("karten", lage.karten.join(","))
    return lage
  }

  _bereichSetzen(bereich) {
    this.bereich = bereich
    clearTimeout(this.timeout)
    this._felderFuellen()
    if (this.hasInputTarget) this.inputTarget.focus()
    this.element.closest("form").requestSubmit()
  }

  // Tab im Suchfeld: reihum durch die angebotenen Bereiche. Nur solange die
  // Liste offen ist und es etwas zu wechseln gibt — sonst bleibt Tab, was es
  // ist (zum nächsten Feld).
  bereichWechseln(event) {
    if (!this._listeOffen()) return
    const angebot = Array.from(document.querySelectorAll("#search_results [data-such-bereich]"))
      .map((k) => k.dataset.suchBereich)
    if (angebot.length < 2) return
    event.preventDefault()
    this._bereichSetzen(naechsterBereich(angebot, this.bereich, event.shiftKey))
  }

  // Die Marke im Feld („in <Projekt>“ / „im Stack“) — der Text kommt mit dem
  // Ergebnis vom Server, damit er den Projektnamen trägt.
  _markeZeigen() {
    const marke = this._feld("marke")
    if (!marke) return
    const text = document.querySelector("#search_results [data-such-marke-text]")?.dataset.suchMarkeText || ""
    marke.textContent = text
    marke.hidden = text === ""
  }

  // Treffer im Bereich „Stack“: Die Card ist offen, blade-link springt hin.
  // Danach den Suchbegriff dort hervorheben. Kurz warten, bis der Sprung
  // (und bei Antworten das Rollen zum Anker) angestoßen ist.
  _fundstelleZeigen(stackId, begriff, rollen = true) {
    if (!stackId || !begriff) return
    clearTimeout(this._markeTimer)
    this._markeTimer = setTimeout(() => {
      const card = Array.from(document.querySelectorAll("article.stack-card[data-uuid]"))
        .find((c) => c.dataset.uuid === stackId)
      markiere(card, begriff, { rollen })
    }, 250)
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
    this._markeZeigen()
  }

  submit() {
    clearTimeout(this.timeout)
    // #2491: Leeres Feld = die Suche ist vorbei, die nächste beginnt bei „alles“.
    if (this._suchbegriff() === "") this.bereich = "alles"
    this.timeout = setTimeout(() => {
      this._felderFuellen()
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
    // #2491: Die Ergebnis-Card nimmt den Bereich mit (im Payload).
    const lage = stackVorhanden() ? this._lage() : { projekt: "", karten: [] }
    const payload = suchPayload(q, bereichText(gueltigerBereich(this.bereich, lage), lage))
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
    return suchPayload(text)
  }

  clear() {
    if (this.hasInputTarget) this.inputTarget.value = ""
    this.bereich = "alles"
    this.verbergen()
  }
}
