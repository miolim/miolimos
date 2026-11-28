import { Controller } from "@hotwired/stimulus"

// #2512 (Hans): Der Antwort-Schlitz im Thread einer Aufgabe und die
// Antwort-Card rechts daneben teilen sich EINEN Entwurf (derselbe
// draft-persist-Schlüssel). Dieser Controller sitzt am Antworten-Bereich und
// hält den Schlitz mit dem Entwurf in Gleichschritt:
//
//   sichern   — vor dem Öffnen der Card: was im Schlitz steht, sofort sichern
//               (sonst fehlen der Card die letzten 500 ms Tippen)
//   neuLaden  — wenn die Card zugeht: den Entwurf aus dem Speicher in den
//               Schlitz holen (leer nach dem Absenden, sonst der Text aus der
//               Card). Der Schlitz war solange ausgeblendet und kennt ihn nicht.
export default class extends Controller {
  static values = { wirt: String }

  connect() {
    this._onZu = (e) => { if (e.detail?.wirt === this.wirtValue) this.neuLaden() }
    window.addEventListener("antwort-card:zu", this._onZu)
  }

  disconnect() {
    window.removeEventListener("antwort-card:zu", this._onZu)
  }

  sichern() {
    // #2549: Ist die Card schon offen, ist der Schlitz ausgeblendet und sein
    // Text veraltet — er darf den Entwurf der Card nicht überschreiben.
    if (this._cardOffen()) return
    const feld = this._feld()
    if (!feld) return
    try {
      const v = feld.textarea.value
      if (v && v.trim().length) localStorage.setItem(feld.key, v)
    } catch (e) { /* Speicher blockiert — die Card startet dann leer */ }
  }

  neuLaden() {
    const feld = this._feld()
    if (!feld) return
    let text = ""
    try { text = localStorage.getItem(feld.key) || "" } catch (e) {}
    const { textarea, huelle, form } = feld
    if (textarea.value === text) return
    // Übernehmen ist kein Tippen: keine Zeiterfassung starten.
    if (form) form.dataset.timerRuhe = "true"
    const cm = this.application.getControllerForElementAndIdentifier(huelle, "cm6-editor")
    if (cm?.view) {
      const doc = cm.view.state.doc
      cm.view.dispatch({ changes: { from: 0, to: doc.length, insert: text } })
    } else {
      textarea.value = text
      textarea.dispatchEvent(new Event("input", { bubbles: true }))
    }
    if (form) delete form.dataset.timerRuhe
    // Der Stand ist gesichert, also keine „ungespeicherte Änderung“.
    textarea.dispatchEvent(new CustomEvent("draft-persist:restored", { bubbles: true }))
    if (!text) huelle.querySelector(":scope > .draft-restored-hint")?.remove()
  }

  _cardOffen() {
    return !!document.querySelector(`.stack-card[data-haengt-an="${CSS.escape(this.wirtValue)}"]`)
  }

  _feld() {
    const huelle = this.element.querySelector("[data-antwort-schlitz] [data-draft-persist-key-value]")
    const textarea = huelle?.querySelector("textarea")
    if (!textarea) return null
    return { huelle, textarea, form: textarea.form, key: `draft:${huelle.dataset.draftPersistKeyValue}` }
  }
}
