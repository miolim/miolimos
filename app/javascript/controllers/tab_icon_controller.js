import { Controller } from "@hotwired/stimulus"
import { iconFuer, topicSvg, iconSvg, alsDatenUrl } from "lib/tab_icon"

// #2625 (Hans): Das Browsertab-Icon folgt dem Stack-Start — Topic als
// farbiges Quadrat mit Anfangsbuchstaben, andere Cards mit ihrem Icon (die
// Vorlagen stehen als <template data-tab-icon="…"> im Layout). Beobachtet
// wird nur die erste Ebene des Stacks (welche Card vorne steht).
const STANDARD = "/icon.png"

export default class extends Controller {
  connect() {
    this._neu = () => this._beobachten()
    document.addEventListener("turbo:load", this._neu)
    this._beobachten()
  }

  disconnect() {
    document.removeEventListener("turbo:load", this._neu)
    this._obs?.disconnect()
  }

  _beobachten() {
    this._obs?.disconnect()
    const stack = document.getElementById("blade_stack_container")
    if (stack) {
      this._obs = new MutationObserver(() => this._setzen())
      this._obs.observe(stack, { childList: true })
    }
    this._setzen()
  }

  _setzen() {
    const link = document.querySelector("link[rel='icon']")
    if (!link) return
    const erste = document.querySelector("#blade_stack_container > .stack-card")
    const art = iconFuer(erste?.dataset.uuid)
    let href = null
    if (art === "topic") {
      // Topic-Cards ohne Daten (Eigenschaften, Render, Verweise): Buchstabe
      // aus dem Slug am Ende der Kennung, Farbe grau.
      const slug = erste.dataset.uuid.replace(/^(list:topic:|topic:|topicprops:|render:topic:|refs:topic:)/, "").split(":")[0]
      href = alsDatenUrl(topicSvg(erste.dataset.tabIconName || slug, erste.dataset.tabIconFarbe))
    } else if (art) {
      const vorlage = document.querySelector(`template[data-tab-icon="${art}"]`)
      if (vorlage) href = alsDatenUrl(iconSvg(vorlage.innerHTML.trim()))
    }
    href ||= STANDARD
    if (link.getAttribute("href") === href) return
    link.setAttribute("href", href)
    link.setAttribute("type", href === STANDARD ? "image/png" : "image/svg+xml")
    // Für Tests und den Beschriftungs-Modus: welche Art gerade gilt.
    document.documentElement.dataset.tabIcon = href === STANDARD ? "" : art
  }
}
