import { Controller } from "@hotwired/stimulus"

// #2848 (aus immoOS #1742 übernommen; Hans dort: „Wenn ich neue Gebäude,
// Einheiten und Mietverhältnisse erfasse, gibt es ein eigenartiges
// Stackverhalten; er wird einmal komplett neu aufgebaut … Stattdessen bitte bei
// der Neuanlage keine Card mehr öffnen, sondern das neu angelegte Item nur in
// der Card, aus der es angelegt wurde, anzeigen.")
//
// Im Kern dasselbe Muster: Wartepunkt aus Aufgabe oder Mail und Unterthema
// liefen als klassischer POST mit Weiterleitung — auf die Wartepunkt-Seite,
// der Stapel war weg. Jetzt schickt dieser Controller das Formular per fetch
// (Accept: JSON) und aktualisiert danach nur die Card, aus der angelegt wurde,
// dazu die offenen Cards, die der Server als betroffen nennt (Eltern, deren
// Zähler sich ändern). `refreshCard` behält Breite, Fokus, Scrollposition und
// den offenen Reiter.
//
// Rückfall: Gibt es keinen Stapel (oder keine umgebende Card), geht das
// Formular den alten Weg.
export default class extends Controller {
  async absenden(event) {
    const form = this.element
    const quelle = form.closest(".stack-card")?.dataset.uuid
    const stack = this.stapel()
    if (!quelle || !stack) return // klassisch absenden lassen

    event.preventDefault()
    const knopf = event.submitter
    // #2198: erst lesen, dann sperren — ein deaktivierter Knopf fehlt in den
    // FormData, und mit ihm sein name/value („Ersetzen" wirkte wie „Ergänzen").
    const daten_formular = new FormData(form, knopf || undefined)
    if (knopf) knopf.disabled = true
    try {
      const res = await fetch(form.action, {
        method: (form.getAttribute("method") || "post").toUpperCase(),
        body: daten_formular,
        headers: { Accept: "application/json" },
        credentials: "same-origin"
      })
      const daten = await res.json().catch(() => ({}))
      if (!res.ok) {
        stack._showBladeError?.(daten.error || `Speichern fehlgeschlagen (${res.status})`)
        return
      }
      const ziele = [quelle, ...(daten.aktualisieren || [])]
        .filter((uuid, i, alle) => alle.indexOf(uuid) === i)
      for (const uuid of ziele) await stack.refreshCard(uuid)
      // Signal für Zuhörer (im Fork zieht #2356 daran verwandte Cards nach).
      this.element.dispatchEvent(new CustomEvent("stapel:gespeichert", { bubbles: true, detail: { uuid: quelle } }))
    } finally {
      if (knopf && knopf.isConnected) knopf.disabled = false
    }
  }

  stapel() {
    const el = document.querySelector("[data-controller~=blade-stack]")
    return el ? window.Stimulus?.getControllerForElementAndIdentifier(el, "blade-stack") : null
  }
}
