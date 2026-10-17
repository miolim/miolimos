import { Controller } from "@hotwired/stimulus"
// Bare Specifier, kein relativer Pfad: Die Importmap pinnt app/javascript/lib
// `under: "lib"` (config/importmap.rb). Ein „../lib/…" steht in keiner
// Importmap, der Browser findet das Modul nicht — und dann laedt der GANZE
// Controller nicht, samt Suchfeld. Der Systemtest zu #1853 hat genau das
// gefunden; im node-Test fiel es nicht auf, der importiert nach Dateipfad.
import { zeileSichtbar } from "lib/listen_filter"

// #306 (Hans): Schlankes Listen-Suchfeld. Tippt der User, werden Rows
// im benannten Item-Selector ausgeblendet, deren sichtbarer Text die
// Query nicht enthaelt (case-insensitive). Reset bei Leeren des Felds.
// Pure Client-side, keine Server-Round-Trips, keine Persistierung.
//
// Markup-Konvention (Beispiel aus einem List-Blade-Card):
//
//   <div data-controller="list-search"
//        data-list-search-selector-value="li">
//     <input type="text" data-list-search-target="input"
//            data-action="input->list-search#filter"
//            placeholder="Suchen …">
//     <ul>
//       <li>Eintrag A</li>
//       <li>Eintrag B</li>
//     </ul>
//     <p data-list-search-target="empty" class="hidden">Keine Treffer.</p>
//   </div>
//
// `selector` ist optional (default `li`). `empty` ist optional;
// wird angezeigt, wenn die Filterung alle Rows versteckt.
// #1853 Punkt 2 (Hans): „ein weiterer Toggle-Button, der zwischen ‚Alle' und
// ‚Stack' umschaltet. Mit Stack sieht man nur die Aufgaben, die im Stack sind."
//
// Das gehoert hierher und nicht auf den Server: Welche Cards offen sind, weiss
// nur der Browser — der Server kennt den Stapel erst, wenn ihm jemand die Liste
// schickt. Derselbe Schnitt wie beim Highlight-Filter (#782).
//
// Der MODUS kommt dagegen vom Server (`stack-only`-Value), damit er wie die
// anderen Umschalter einen Card-Neuaufbau und einen Stapel-Wechsel uebersteht.
// Zeilen sagen per `data-stack-uuid`, zu welcher Card sie gehoeren; eine Zeile
// ohne das Attribut ist von diesem Modus nicht betroffen.
export default class extends Controller {
  static targets = ["input", "empty", "count"]
  static values  = {
    selector: { type: String, default: "li" },
    debounce: { type: Number, default: 120 },
    stackOnly: { type: Boolean, default: false }
  }

  connect() {
    this._timer = null
    if (this.stackOnlyValue) {
      // Oeffnet oder schliesst jemand eine Card, aendert sich die Auswahl.
      this._beobachteStapel()
      this._apply()
    } else if (this.hasCountTarget) {
      // #484 (Hans, 2026-06-03): initialen „angezeigt"-Zaehler setzen.
      this._updateCount()
    }
  }

  disconnect() {
    if (this._timer) clearTimeout(this._timer)
    this._stapelBeobachter?.disconnect()
  }

  _beobachteStapel() {
    const stapel = this.element.closest('[data-controller~="blade-stack"]')
    if (!stapel || typeof MutationObserver === "undefined") return
    this._stapelBeobachter = new MutationObserver(() => {
      if (this._stapelTimer) clearTimeout(this._stapelTimer)
      this._stapelTimer = setTimeout(() => this._apply(), 50)
    })
    this._stapelBeobachter.observe(stapel, { childList: true, subtree: true })
  }

  // Kennungen der offenen Cards. Ueber den blade-stack-Controller, wenn er
  // erreichbar ist — sonst direkt aus dem DOM, damit der Modus auch in einer
  // Card ohne Stapel (Vollansicht) nicht die ganze Liste leert.
  _offeneKennungen() {
    const stapel = this.element.closest('[data-controller~="blade-stack"]')
    if (!stapel) return null
    return new Set(Array.from(stapel.querySelectorAll(".stack-card[data-uuid]"))
      .map(el => el.dataset.uuid))
  }

  // Die Entscheidung je Zeile steht als reine Funktion in lib/listen_filter.
  _sichtbar(row, q, offene) {
    return zeileSichtbar({ text: row.textContent || "", kennung: row.dataset.stackUuid || null },
                         { q, nurStapel: this.stackOnlyValue, offene })
  }

  filter() {
    if (this._timer) clearTimeout(this._timer)
    this._timer = setTimeout(() => this._apply(), this.debounceValue)
  }

  _apply() {
    const q = (this.inputTarget.value || "").trim().toLowerCase()

    // #333 (Hans, 2026-05-24): Disclosure-Gruppen waehrend der Suche
    // expanden, damit auch in collapsed Gruppen Treffer sichtbar sind.
    // Snapshot des Initial-Zustands beim ERSTEN nicht-leeren Input;
    // beim Zuruecksetzen aufs leere Feld wieder herstellen.
    if (q && !this._disclosureSnapshot) {
      this._disclosureSnapshot = this._snapshotDisclosures()
      this._expandAll()
    } else if (!q && this._disclosureSnapshot) {
      this._restoreDisclosures(this._disclosureSnapshot)
      this._disclosureSnapshot = null
    }

    const rows = this.element.querySelectorAll(this.selectorValue)
    // #1853: EINMAL je Durchlauf lesen, nicht je Zeile.
    const offene = this.stackOnlyValue ? this._offeneKennungen() : null
    let visible = 0
    rows.forEach(row => {
      const match = this._sichtbar(row, q, offene)
      row.classList.toggle("list-search-hidden", !match)
      // #599: Zeilen, die ein anderer Filter (content-filter) versteckt,
      // zaehlen nicht als angezeigt.
      if (match && !row.classList.contains("hidden")) {
        visible++
        // Bei einem Klick auf eine Trefferzeile soll der erweiterte
        // Zustand der Disclosures bestehen bleiben (Hans-Spec): wir
        // verwerfen den Snapshot.
        if (q && !row.dataset.listSearchClickBound) {
          row.dataset.listSearchClickBound = "1"
          row.addEventListener("click", () => { this._disclosureSnapshot = null })
        }
      }
    })
    if (this.hasEmptyTarget) {
      // #1853: „keine Treffer" gilt auch, wenn der Stapel-Modus alles
      // ausblendet — ohne Suchbegriff staende sonst eine leere Liste ohne Wort.
      this.emptyTarget.classList.toggle("hidden", visible > 0 || (!q && !this.stackOnlyValue))
    }
    // #484 (Hans, 2026-06-03): „angezeigt"-Zaehler live aktualisieren.
    if (this.hasCountTarget) this.countTarget.textContent = visible
  }

  // Sichtbare (nicht via Suche ausgeblendete) Rows zaehlen.
  _updateCount() {
    const rows = this.element.querySelectorAll(this.selectorValue)
    let visible = 0
    rows.forEach(r => {
      if (!r.classList.contains("list-search-hidden") && !r.classList.contains("hidden")) visible++
    })
    this.countTarget.textContent = visible
  }

  _snapshotDisclosures() {
    return Array.from(this.element.querySelectorAll('[data-controller~="disclosure"]'))
      .map(el => ({ el, collapsed: el.dataset.collapsed === "true" }))
  }

  _expandAll() {
    if (!this._disclosureSnapshot) return
    this._disclosureSnapshot.forEach(({ el }) => {
      const ctrl = this.application.getControllerForElementAndIdentifier(el, "disclosure")
      if (ctrl && typeof ctrl.expand === "function") ctrl.expand()
    })
  }

  _restoreDisclosures(snapshot) {
    snapshot.forEach(({ el, collapsed }) => {
      const ctrl = this.application.getControllerForElementAndIdentifier(el, "disclosure")
      if (!ctrl) return
      if (collapsed && typeof ctrl.collapseIfOpen === "function") ctrl.collapseIfOpen()
      else if (!collapsed && typeof ctrl.expand === "function") ctrl.expand()
    })
  }
}
