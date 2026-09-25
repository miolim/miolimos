import { Controller } from "@hotwired/stimulus"

// immoOS #1658 R11 (Hans): „Können die Marker im Hilfetext als Highlighter
// funktionieren? Wenn man sie im Ansichts-Modus anklickt, werden sie in der
// geöffneten Card gehighlighted."
//
// Ein Klick auf eine Beschriftung oder ein Symbol im Hilfetext sucht das
// gemeinte Element in den offenen Karten und hebt es kurz hervor. Gesucht wird
// in dieser Reihenfolge:
//   :ui:      → das registrierte Bedienelement (data-ui-icon)
//   :icon:    → das Symbol (data-icon)
//   :bereich: → die Überschrift mit diesem Schlüssel (data-i18n-key)
//   sonst     → ein Element, dessen sichtbarer Text die Beschriftung IST
//
// Gesucht wird in den Karten NEBEN der Hilfe — in ihr selbst steht das Wort ja
// schon.
export default class extends Controller {
  static values = { dauer: { type: Number, default: 2500 } }

  zeigen(event) {
    const marker = event.target.closest("[data-hilfe-schluessel]")
    if (!marker) return

    event.preventDefault()
    const ziel = this._finden(marker.dataset.hilfeArt,
                              marker.dataset.hilfeSchluessel,
                              marker.textContent.trim())
    if (!ziel) {
      // #1658 R14 (Hans: „hebt gar nicht hervor"): Zwei verschiedene Lagen,
      // die sich für den Nutzer gleich anfühlen. Steht die Hilfe ALLEIN (sie
      // lässt sich über /help/<schlüssel> als eigene Seite öffnen), gibt es
      // überhaupt nichts zu zeigen — das ist keine Fehlfunktion, sondern eine
      // fehlende Card daneben. Die alte Meldung sagte das nicht.
      this._melden(this._nachbarkarten().length === 0
        ? window.t("hilfe.zeiger_allein")
        : window.t("hilfe.nicht_sichtbar"))
      return
    }

    // #1658 R12 (Hans): „Die Hervorhebung … wieder entfernen. Sie soll nicht
    // dauerhaft stehenbleiben." Beim zweiten Klick löschte ich zwar den Timer,
    // die Markierung des VORIGEN Ziels blieb aber stehen. Deshalb erst alles
    // aufräumen, dann markieren — und der Timer räumt ebenfalls alles ab.
    this._aufraeumen()
    // #1658 R16 (Hans): „Hier wird beim Klick auf den Marker ‚Gebäude' in der
    // Inhaltskarte nicht hervorgehoben." Das Ziel lag in einem anderen Reiter:
    // gefunden wurde es, nur zeigte die Card etwas anderes — eine Markierung
    // auf einer verborgenen Stelle sieht aus wie gar keine. Also erst den
    // Reiter öffnen, in dem die Stelle liegt.
    this._reiterOeffnen(ziel)
    this._aufklappen(ziel)
    ziel.scrollIntoView({ block: "center", behavior: "smooth" })
    ziel.classList.add("hilfe-gezeigt")
    clearTimeout(this._timer)
    this._timer = setTimeout(() => this._aufraeumen(), this.dauerValue)
  }

  _aufraeumen() {
    document.querySelectorAll(".hilfe-gezeigt").forEach((el) => el.classList.remove("hilfe-gezeigt"))
  }

  // Liegt die Stelle in einem verborgenen Reiter, wird dieser geöffnet — der
  // Reiter-Controller kann das von außen (`zeige`, aus #1566 R3). Zeigt der
  // Marker auf den REITER selbst, wird er ebenfalls geöffnet: Wer in der Hilfe
  // „Gebäude" anklickt, will den Gebäude-Reiter sehen, nicht nur sein Symbol.
  _reiterOeffnen(el) {
    if (el.matches?.('[data-simple-tabs-target="tab"]')) {
      const leiste = el.closest('[data-controller~="simple-tabs"]')
      const c = leiste && window.Stimulus?.getControllerForElementAndIdentifier(leiste, "simple-tabs")
      if (c && el.dataset.name) { c.zeige(el.dataset.name); return }
    }

    const panel = el.closest('[data-simple-tabs-target="panel"]')
    if (!panel || !panel.dataset.name) return

    const wurzel = panel.closest('[data-controller~="simple-tabs"]')
    if (!wurzel) return

    window.Stimulus?.getControllerForElementAndIdentifier(wurzel, "simple-tabs")?.zeige(panel.dataset.name)
  }

  // #1720 (aus immoOS #1717; Hans dort): „Diese Pop-Up Formulare sind schwierig mit der
  // Hilfe-Card anzusprechen." Zeigt ein Marker auf ein Feld in einem
  // zugeklappten Anlege-Formular (shared/section_header formular:) oder in
  // einem geschlossenen Popup (<details>), wird es erst geöffnet — wie ein
  // verborgener Reiter. Eine Markierung auf Unsichtbarem sieht aus wie keine.
  _aufklappen(el) {
    const formular = el.closest?.("[data-bereich-formular]")
    if (formular) formular.hidden = false
    // Zeigt der Marker auf das Plus selbst (das <summary>), bleibt das Popup zu —
    // gemeint ist der Knopf, nicht sein Formular.
    let details = el.closest?.("details:not([open])")
    while (details) {
      if (!el.closest("summary")?.parentElement?.isSameNode(details)) details.open = true
      details = details.parentElement?.closest("details:not([open])")
    }
  }

  // #1658 R16 (Hans): „Wenn es zwei identische Icons auf einer Karte gibt, kann
  // nicht das spezifische hervorgehoben werden … Wenn man in der Hilfe auf
  // eines klickt, wird nichts hervorgehoben." Sichtbares zuerst: Von mehreren
  // gleichen Symbolen ist das gemeint, das gerade auf dem Bildschirm steht.
  // Bleibt nur ein verborgenes übrig, wird es genommen — dann öffnet der
  // Aufrufer dessen Reiter.
  _sichtbar(el) {
    if (typeof el.checkVisibility === "function") return el.checkVisibility({ checkVisibilityCSS: true })
    return el.getClientRects().length > 0
  }

  // immoOS #1716 (Hans): „Wenn die Hilfe Card geöffnet ist, bekommen alle
  // Marker, die in der Hilfe-Card erwähnt werden, einen leichten blauen
  // Hintergrundschatten, wenn ich die UMSCHALT-Taste gedrückt halte. Dann kann
  // ich diese Marker auf der Inhalts-Card anklicken und sie werden auf der
  // Hilfe-Card entsprechend in den Fokus gescrollt und gehighlighted."
  //
  // Die Rückrichtung ist dieselbe Suche wie `zeigen`, nur für alle Marker auf
  // einmal. Umschalt+Klick ist sonst das Öffnen-Menü (#1674) — auf einem
  // leuchtenden Element gewinnt der Sprung in die Hilfe (Hans: „Dann a) bitte").
  // Deshalb hängen Maus und Klick am WINDOW in der Capture-Phase: Sie kommen
  // vor jedem Handler der Card an.
  connect() {
    this._tasteRunter = (e) => {
      if (e.key === "Shift" && !e.repeat && !this._inEingabe(e.target)) this._rueckwegAn()
    }
    this._tasteHoch = (e) => { if (e.key === "Shift") this._rueckwegAus() }
    this._fensterWeg = () => this._rueckwegAus()
    // Umschalt+Maus zieht sonst eine Textauswahl auf — das geschieht schon beim
    // Drücken, nicht erst beim Klick (#1509).
    this._mausRunter = (e) => {
      if (!this._rueckwegZiel(e)) return
      e.preventDefault()
      e.stopPropagation()
    }
    this._klick = (e) => {
      const ziel = this._rueckwegZiel(e)
      if (!ziel) return
      e.preventDefault()
      e.stopImmediatePropagation()
      this._inDerHilfeZeigen(ziel)
    }
    document.addEventListener("keydown", this._tasteRunter, true)
    document.addEventListener("keyup", this._tasteHoch, true)
    window.addEventListener("blur", this._fensterWeg)
    window.addEventListener("mousedown", this._mausRunter, true)
    window.addEventListener("click", this._klick, true)
  }

  // Wird die Hilfe-Card geschlossen, darf draußen nichts markiert bleiben.
  disconnect() {
    clearTimeout(this._timer)
    this._aufraeumen()
    this._rueckwegAus()
    document.removeEventListener("keydown", this._tasteRunter, true)
    document.removeEventListener("keyup", this._tasteHoch, true)
    window.removeEventListener("blur", this._fensterWeg)
    window.removeEventListener("mousedown", this._mausRunter, true)
    window.removeEventListener("click", this._klick, true)
  }

  // Beim Tippen ist Umschalt die Großschreibung, kein Befehl.
  _inEingabe(el) {
    return !!el?.closest?.("input, textarea, select, [contenteditable=''], [contenteditable='true']")
  }

  // Jedes sichtbare Ziel bekommt den Schein; gemerkt wird, welche Marker der
  // Hilfe es erwähnen — ein Symbol kann an mehreren Stellen im Text stehen.
  _rueckwegAn() {
    this._rueckwegAus()
    const ziele = new Map()
    this.element.querySelectorAll("[data-hilfe-schluessel]").forEach((marker) => {
      const ziel = this._finden(marker.dataset.hilfeArt, marker.dataset.hilfeSchluessel,
                                marker.textContent.trim())
      // Was man nicht sieht (anderer Reiter), leuchtet nicht — erwähnt die
      // Hilfe den Reiter selbst, leuchtet eben der.
      if (!ziel || !this._sichtbar(ziel)) return
      if (!ziele.has(ziel)) ziele.set(ziel, [])
      ziele.get(ziel).push(marker)
    })
    ziele.forEach((_, ziel) => ziel.classList.add("hilfe-rueckweg"))
    this._ziele = ziele
  }

  _rueckwegAus() {
    this._ziele?.forEach((_, ziel) => ziel.classList.remove("hilfe-rueckweg"))
    this._ziele = null
  }

  // Das leuchtende Element DIESER Hilfe unter dem Mauszeiger — nur mit Umschalt.
  _rueckwegZiel(e) {
    if (!e.shiftKey || !this._ziele || e.button !== 0) return null
    let el = e.target?.closest?.(".hilfe-rueckweg")
    while (el && !this._ziele.has(el)) el = el.parentElement?.closest(".hilfe-rueckweg")
    return el
  }

  // Ein weiterer Klick auf dasselbe Ziel springt zur nächsten Erwähnung.
  _inDerHilfeZeigen(ziel) {
    const marker = this._ziele.get(ziel)
    this._stelle = this._stelle || new WeakMap()
    const i = this._stelle.get(ziel) || 0
    this._stelle.set(ziel, (i + 1) % marker.length)

    this._aufraeumen()
    const stelle = marker[i % marker.length]
    stelle.scrollIntoView({ block: "center", behavior: "smooth" })
    stelle.classList.add("hilfe-gezeigt")
    clearTimeout(this._timer)
    this._timer = setTimeout(() => this._aufraeumen(), this.dauerValue)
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

  // Der Text, den das Element SELBST beisteuert — ohne den seiner Kinder.
  // Ohne das trifft keine Beschriftung, hinter der noch etwas steht („(optional)",
  // ein Zähler, ein Symbol); mit `children.length === 0` fiel sie ganz durch.
  _eigenerText(el) {
    return [...el.childNodes]
      .filter((n) => n.nodeType === Node.TEXT_NODE)
      .map((n) => n.textContent)
      .join(" ")
      .replace(/\s+/g, " ")
      .trim()
  }

  // Die Karten NEBEN der Hilfe — in ihr selbst steht das Wort ja schon.
  _nachbarkarten() {
    return [...document.querySelectorAll("article.stack-card")]
      .filter((c) => !String(c.dataset.uuid || "").startsWith("help:"))
  }

  _ausserhalbDerHilfe(el) {
    const karte = el.closest("article.stack-card")
    return !karte || !String(karte.dataset.uuid || "").startsWith("help:")
  }

  _finden(art, schluessel, text) {
    // #1658 R15 (Hans): „Bitte Such-/Filterfelder mit als Marker-Ziel
    // aufnehmen." Manche davon stehen NEBEN den Karten — die große Suche in der
    // Kopfleiste, Einträge der Seitenleiste. Deshalb zuerst die Nachbarkarten
    // (dort ist der Bezug am engsten) und danach der Rest der Seite, nur ohne
    // die Hilfe selbst: In ihr steht das gesuchte Wort ja schon.
    const karten = [...this._nachbarkarten(), document.body]
    const sicher = window.CSS?.escape ? CSS.escape(schluessel) : schluessel
    // In der Hilfe selbst darf nichts getroffen werden — sonst zeigt der Klick
    // auf das Wort, auf das er gerade gedrückt wurde.
    // #1658 R16 (Hans): „Wenn es zwei identische Icons auf einer Karte gibt,
    // kann nicht das spezifische hervorgehoben werden." Von mehreren gleichen
    // Zielen ist das gemeint, das gerade zu SEHEN ist — das erste im Markup
    // kann in einem anderen Reiter liegen. Ist keines sichtbar, wird das erste
    // genommen; dessen Reiter öffnet der Aufrufer dann.
    //
    // #1720 (aus immoOS #1716 R2; Hans dort: „Hier funktioniert es für :bereich:real_estate.
    // buildings.title: nicht. Aber auch der Klick in der Hilfe auf den Marker
    // highlightet nicht auf der Inhalts-Card."): Gesucht wurde Card für Card,
    // und in JEDER Card lief der Text-Rückfall, bevor die nächste Card an die
    // Reihe kam. Steht links die Grundstücksliste, fand „Gebäude" dort ein
    // beliebiges <span>Gebäude</span> — die Überschrift mit genau diesem
    // Schlüssel auf der Grundstücks-Card kam nie dran. Jetzt geht jede Stufe
    // über ALLE Cards, bevor die nächste, schwächere drankommt: der Schlüssel
    // schlägt den Text, egal in welcher Card.
    const suchen = (wahl, pruefen = () => true) => {
      const alle = karten.flatMap((karte) => [...karte.querySelectorAll(wahl)])
        .filter((el) => this._ausserhalbDerHilfe(el) && pruefen(el))
      return alle.find((el) => this._sichtbar(el)) || alle[0]
    }

    if (art === "ui")   return suchen(`[data-ui-icon="${sicher}"]`) || null
    if (art === "icon") return suchen(`[data-icon="${sicher}"]`) || null
    if (art !== "feld" && art !== "bereich") return null

    // #1658 R14 (Hans: „hebt gar nicht hervor"): Der Schlüssel zuerst — seit
    // R12 tragen auch dt/label/th/legend ihren `data-i18n-key`. Vorher suchte
    // `:feld:` NUR über den sichtbaren Text; genau daran scheiterte
    // „Bezeichnung", weil auf der Grundstücks-Card „(optional)" als eigenes
    // Element dahinter steht und der Text deshalb nie exakt passte.
    return suchen(`[data-i18n-key="${sicher}"]`) ||
      // Rückfall: was auf dem Bildschirm steht. Verglichen wird der EIGENE Text
      // des Elements (ohne den seiner Kinder) — „Bezeichnung (optional)" ist
      // ein <dt> mit einem <span> darin, und gemeint ist trotzdem das <dt>.
      suchen("label, th, dt, legend, summary, h1, h2, h3, h4, span, div, button, a",
             (el) => this._eigenerText(el) === text) ||
      // #1658 R13 (Hans): Manche Felder tragen ihre Beschriftung nur als
      // Platzhalter im Eingabefeld — sichtbarer Text ist sie trotzdem. Das
      // sind vor allem die Such- und Filterfelder (R15).
      suchen("input[placeholder], textarea[placeholder]",
             (el) => el.getAttribute("placeholder").trim() === text) ||
      // #1658 R16 (Hans): „… wird beim Klick auf den Marker ‚Gebäude' in der
      // Inhaltskarte nicht hervorgehoben." Die Reiter der Card sind
      // ICON-Reiter — ihr Name steht nur im Tooltip. Wer „Gebäude" schreibt,
      // meint den Reiter; ohne diese Stufe gab es dafür kein Ziel.
      suchen("[title], [aria-label], [data-label]",
             (el) => [el.getAttribute("title"), el.getAttribute("aria-label"), el.dataset.label]
               .some((a) => (a || "").trim() === text)) ||
      null
  }
}
