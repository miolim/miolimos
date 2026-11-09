import { Controller } from "@hotwired/stimulus"

// #2278 Stufe 2/3 (Hans: „OK, dann bitte Stufe 2 und 3 ergänzen."): Gespräch
// nachträglich umsortieren — man muss vorher nicht wissen, ob etwas Haupt-
// oder Nebenfrage ist.
//
// An einer Antwortkarte:  umschalten (Feld auf/zu), verschieben, abschnittSpeichern
// An einer Faden-Zeile:   befoerdern (zur eigenen Aufgabe), zurueckholen (Hauptstrom)
//
// Der Server (TaskRepliesController) antwortet JSON; danach wird die Card der
// Aufgabe neu geladen — das Gespräch kann sich an vielen Stellen geändert haben.
export default class extends Controller {
  static targets = ["feld", "ziel", "folgende", "abschnitt"]
  static values  = { task: Number, uuid: String, haupt: Boolean, eltern: String, anker: String }

  umschalten() {
    if (!this.hasFeldTarget) return
    const auf = this.feldTarget.hidden
    this.feldTarget.hidden = !auf
    if (auf) this.#zieleFuellen()
  }

  async verschieben() {
    const ziel = this.zielTarget.value
    if (!ziel) return
    const folgende = this.hasFolgendeTarget && this.folgendeTarget.checked
    await this.#senden("PATCH", `/tasks/${this.taskValue}/replies/${this.uuidValue}/verschieben`,
                       { ziel, folgende: folgende ? "1" : "" })
  }

  async abschnittSpeichern() {
    await this.#senden("PATCH", `/tasks/${this.taskValue}/replies/${this.uuidValue}/abschnitt`,
                       { titel: this.abschnittTarget.value })
  }

  async befoerdern(event) {
    event?.preventDefault()
    const titel = window.prompt(window.t("js.gespraech.befoerdern_titel"), "")
    if (titel === null) return
    const daten = await this.#senden("POST", `/tasks/${this.taskValue}/replies/faden_befoerdern`,
                                     { eltern: this.elternValue, anker: this.ankerValue, titel })
    if (daten?.task_id) {
      const stack = this.#stack()
      if (stack) await stack.appendCard(`task:${daten.task_id}`)
    }
  }

  async zurueckholen(event) {
    event?.preventDefault()
    if (!window.confirm(window.t("js.gespraech.zurueckholen_frage"))) return
    await this.#senden("POST", `/tasks/${this.taskValue}/replies/faden_zurueckholen`,
                       { eltern: this.elternValue, anker: this.ankerValue })
  }

  // Ziele: alle Antworten im Hauptstrom dieser Aufgabe (außer dieser), dazu
  // „Hauptstrom", wenn die Antwort gerade in einem Nebenfaden steht (steht
  // schon serverseitig in der Auswahl).
  #zieleFuellen() {
    const auswahl = this.zielTarget
    auswahl.querySelectorAll("option[data-antwort]").forEach(o => o.remove())
    const leer = document.createElement("option")
    leer.value = ""
    leer.textContent = window.t("js.gespraech.ziel_waehlen")
    leer.dataset.antwort = ""
    auswahl.prepend(leer)
    document.querySelectorAll(`#task_replies_list_${this.taskValue} > li[id^='reply_']`).forEach(li => {
      const uuid = li.id.replace(/^reply_/, "")
      if (uuid === this.uuidValue) return
      const nr   = li.querySelector(".tabular-nums")?.textContent?.trim() || ""
      const wer  = li.querySelector(".font-medium")?.textContent?.trim() || ""
      const text = (li.querySelector(".markdown-body")?.textContent || "").replace(/\s+/g, " ").trim().slice(0, 50)
      const o = document.createElement("option")
      o.value = uuid
      o.dataset.antwort = uuid
      o.textContent = `${window.t("js.gespraech.nebenfaden_von")} ${nr} ${wer}: ${text}`
      auswahl.appendChild(o)
    })
    auswahl.value = ""
  }

  async #senden(methode, url, daten) {
    const fd = new FormData()
    Object.entries(daten).forEach(([k, v]) => fd.append(k, v ?? ""))
    const res = await fetch(url, {
      method: methode,
      headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "",
                 "Accept": "application/json" },
      body: fd
    })
    const json = await res.json().catch(() => ({}))
    if (!res.ok) {
      this.#toast(json.error || window.t("js.gespraech.fehlgeschlagen"))
      return null
    }
    await this.#neuLaden()
    return json
  }

  async #neuLaden() {
    const stack = this.#stack()
    const schluessel = `task:${this.taskValue}`
    if (stack && document.querySelector(`.stack-card[data-uuid="${schluessel}"]`)) {
      await stack.refreshCard(schluessel)
    } else {
      window.Turbo?.visit(window.location.href, { action: "replace" })
    }
  }

  #stack() {
    const el = document.querySelector("[data-controller~=blade-stack]")
    return el ? this.application.getControllerForElementAndIdentifier(el, "blade-stack") : null
  }

  // Wie paragraph-actions: Meldung in den Toast-Stapel der Seite.
  #toast(text) {
    const stapel = document.getElementById("toast_stack")
    if (!stapel) { window.alert(text); return }
    const div = document.createElement("div")
    div.setAttribute("data-controller", "toast")
    div.setAttribute("data-toast-timeout-value", "6000")
    div.className = "flex items-start gap-3 bg-slate-900 text-white text-sm px-3 py-2 rounded shadow-lg"
    div.textContent = text
    stapel.appendChild(div)
  }
}
