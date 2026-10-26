import { Controller } from "@hotwired/stimulus"
// Bare Specifier, kein relativer Pfad: Die Importmap pinnt app/javascript/lib
// `under: "lib"`. Ein „../lib/…" steht in keiner Importmap und killt den
// ganzen Controller (#1853-Lektion).
import { themaFuerBot } from "lib/quickadd_bot_preset"

// #355 (Hans, 2026-05-25): Voreinstellungen fuer den Quick-Create-
// Task-Slot in der Systemrow (Topic + Zugewiesen), localStorage-
// persistent.
//
// #641 (Hans, 2026-06-12): statt EINEM impliziten Default gibt es
// jetzt VIER benannte Presets (cat/squirrel/bird/fish) als Icon-Reihe.
// Klick auf ein Tier aktiviert sein Preset (laedt Topic+Zugewiesen);
// Aenderungen an den Selects speichern in das AKTIVE Preset. Das
// zuletzt aktive Preset wird gemerkt und beim naechsten Aufruf
// wiederhergestellt.
//
// Storage-Keys:
//   quickadd.task.preset                  — Name des aktiven Presets
//   quickadd.task.preset.<name>.topic_id
//   quickadd.task.preset.<name>.assignee_id
// Legacy (#355): quickadd.task.topic_id / .assignee_id — werden einmalig
// ins cat-Preset uebernommen.
export default class extends Controller {
  static targets = ["topic", "assignee", "preset", "botSlot"]
  static values  = { botTitleTemplate: String }

  static BASE    = "quickadd.task"
  static PRESETS = ["cat", "squirrel", "bird", "fish"]
  // #2085: Der Bot ist KEIN gespeichertes Preset. Er wird nie in den
  // localStorage geschrieben und nie als „zuletzt aktiv" gemerkt — er ist
  // aus dem Stapel abgeleitet und gilt nur, solange das Thema offen ist.
  static BOT = "bot"

  connect() {
    this._migrateLegacy()
    this.active = this._get(`${this.constructor.BASE}.preset`) || "cat"
    if (!this.constructor.PRESETS.includes(this.active)) this.active = "cat"
    this._applyPreset(this.active)
    // #2085: „Topic-Agent first" (Hans) — liegt rechts ein Thema mit Agent,
    // gewinnt es gegen das gemerkte Preset.
    this._botPruefen()
    this._highlight()
    // #367: Nach Form-Submit reseted Turbo das <form> auf "". Vorbeugen:
    // turbo:submit-end → aktives Preset erneut anwenden.
    this._onSubmitEnd = () => {
      requestAnimationFrame(() => { this._applyPreset(this.active); this._highlight() })
    }
    this.element.addEventListener("turbo:submit-end", this._onSubmitEnd)
    // #2085: Der Stapel aendert sich, waehrend die Leiste offen bleibt (sie
    // sitzt im Kopfbereich und wird nie neu aufgebaut). Ohne Beobachter
    // zeigte der Knopf den Stand vom Seitenaufbau.
    this._stapelBeobachten()
  }

  disconnect() {
    if (this._onSubmitEnd) this.element.removeEventListener("turbo:submit-end", this._onSubmitEnd)
    this._stapelBeobachter?.disconnect()
    if (this._stapelTimer) clearTimeout(this._stapelTimer)
  }

  _stapelBeobachten() {
    const stapel = document.getElementById("blade_stack_container")
    if (!stapel || typeof MutationObserver === "undefined") return
    this._stapelBeobachter = new MutationObserver(() => {
      if (this._stapelTimer) clearTimeout(this._stapelTimer)
      this._stapelTimer = setTimeout(() => { this._botPruefen(); this._highlight() }, 50)
    })
    this._stapelBeobachter.observe(stapel, { childList: true })
  }

  // ── #2085: Kontext-Vorauswahl ──────────────────────────────────────────
  //
  // Welches Thema maszgeblich ist, entscheidet lib/quickadd_bot_preset
  // (reine Funktion, node-geprueft). Hier nur DOM: Kennungen sammeln,
  // Agenten nachschlagen, Knopf zeigen oder verbergen.
  _botPruefen() {
    const option = this._botOption()
    this._botOptionAktuell = option
    const knopf = this._botKnopf()
    if (knopf) knopf.hidden = !option

    if (!option) {
      // Thema zu, Knopf weg — dann gilt wieder das gemerkte Preset.
      if (this.active === this.constructor.BOT) {
        this.active = this._get(`${this.constructor.BASE}.preset`) || "cat"
        this._applyPreset(this.active)
      }
      return
    }
    if (knopf) {
      knopf.title = (this.botTitleTemplateValue || "")
        .replace("%{thema}", option.textContent.trim())
        .replace("%{agent}", option.dataset.agentName || "")
    }
    // „Topic-Agent first": Er gewinnt gegen das gemerkte Preset.
    this.active = this.constructor.BOT
    this._botAnwenden(option)
  }

  // Die Themen-Option, die zum maszgeblichen Stapel-Thema gehoert, oder null.
  _botOption() {
    if (!this.hasTopicTarget) return null
    const stapel = document.getElementById("blade_stack_container")
    if (!stapel) return null
    const kennungen = Array.from(stapel.querySelectorAll(".stack-card[data-uuid]"))
      .map(el => el.dataset.uuid)
    // Nur Optionen MIT Agent gelten — abgeschaltete Agenten tragen schon
    // serverseitig keinen (Hans' Antwort 4).
    const optionen = Array.from(this.topicTarget.options)
    const nachSlug = new Map(optionen.filter(o => o.dataset.slug).map(o => [o.dataset.slug, o]))
    const slug = themaFuerBot(kennungen, s => !!nachSlug.get(s)?.dataset.agentId)
    return slug ? nachSlug.get(slug) : null
  }

  _botKnopf() {
    return this.presetTargets.find(b => b.dataset.preset === this.constructor.BOT) || null
  }

  _botAnwenden(option) {
    if (this.hasTopicTarget) this.topicTarget.value = option.value
    if (this.hasAssigneeTarget) {
      const id = option.dataset.agentId || ""
      const da = Array.from(this.assigneeTarget.options).some(o => o.value === id)
      this.assigneeTarget.value = da ? id : ""
    }
  }

  // Klick auf ein Tier-Icon: Preset aktivieren + dessen Werte laden.
  selectPreset(event) {
    const name = event.currentTarget.dataset.preset
    // #2085: Der Bot wird angewandt, aber NICHT gemerkt — er gilt nur,
    // solange sein Thema im Stapel liegt.
    if (name === this.constructor.BOT) {
      if (!this._botOptionAktuell) return
      this.active = name
      this._botAnwenden(this._botOptionAktuell)
      this._highlight()
      return
    }
    if (!this.constructor.PRESETS.includes(name)) return
    this.active = name
    this._set(`${this.constructor.BASE}.preset`, name)
    this._applyPreset(name)
    this._highlight()
  }

  saveTopic()    { this._persist(this.hasTopicTarget && this.topicTarget,       "topic_id") }
  saveAssignee() { this._persist(this.hasAssigneeTarget && this.assigneeTarget, "assignee_id") }

  _applyPreset(name) {
    this._restoreSelect(this.hasTopicTarget    && this.topicTarget,    `${this.constructor.BASE}.preset.${name}.topic_id`)
    this._restoreSelect(this.hasAssigneeTarget && this.assigneeTarget, `${this.constructor.BASE}.preset.${name}.assignee_id`)
  }

  _highlight() {
    this.presetTargets.forEach(btn => {
      const on = btn.dataset.preset === this.active
      btn.classList.toggle("bg-emerald-100", on)
      btn.classList.toggle("text-emerald-800", on)
      btn.classList.toggle("ring-1", on)
      btn.classList.toggle("ring-emerald-400", on)
      btn.classList.toggle("text-slate-400", !on)
    })
  }

  // #2085 (Hans: „kontextabhaengig und soll nicht manuell ueberschrieben
  // werden koennen"): Bei aktivem Bot wird NICHTS gespeichert. Wer an den
  // Feldern dreht, loest ihn ab — die vier gespeicherten Presets bleiben
  // unberuehrt. Ohne diese Weiche uebeschriebe ein Dreh am Auswahlfeld ein
  // gespeichertes Preset, also stiller Datenverlust.
  _persist(el, field) {
    if (!el) return
    if (this.active === this.constructor.BOT) {
      this.active = this._get(`${this.constructor.BASE}.preset`) || "cat"
      this._highlight()
      return
    }
    this._set(`${this.constructor.BASE}.preset.${this.active}.${field}`, el.value ?? "")
  }

  _restoreSelect(el, key) {
    if (!el) return
    const v = this._get(key)
    // Kein gespeicherter Wert → leer ("kein Topic" / "mir").
    const target = v === null ? "" : v
    const opt = Array.from(el.options).find(o => o.value === target)
    el.value = opt ? target : ""
  }

  // Einmalige Uebernahme der alten Einzel-Keys (#355) ins cat-Preset.
  _migrateLegacy() {
    const base = this.constructor.BASE
    const oldTopic    = this._get(`${base}.topic_id`)
    const oldAssignee = this._get(`${base}.assignee_id`)
    if (oldTopic === null && oldAssignee === null) return
    if (this._get(`${base}.preset.cat.topic_id`) === null && oldTopic !== null) {
      this._set(`${base}.preset.cat.topic_id`, oldTopic)
    }
    if (this._get(`${base}.preset.cat.assignee_id`) === null && oldAssignee !== null) {
      this._set(`${base}.preset.cat.assignee_id`, oldAssignee)
    }
    try {
      localStorage.removeItem(`${base}.topic_id`)
      localStorage.removeItem(`${base}.assignee_id`)
    } catch (_e) {}
  }

  _get(key) {
    try { return localStorage.getItem(key) } catch (_e) { return null }
  }

  _set(key, value) {
    try { localStorage.setItem(key, value) } catch (_e) {}
  }
}
