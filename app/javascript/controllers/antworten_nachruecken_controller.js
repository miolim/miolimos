import { Controller } from "@hotwired/stimulus"
import { sichtbarkeit, nachGeruecktZahl, gelesen } from "lib/antworten_nachruecken"

// #2153 (Hans): „Will man die drittletzte Antwort anschauen, muss man aber
// alle älteren Antworten ausklappen. Das kann ggf. hin- und hergescrolle
// bedeuten." — Deshalb rückt die eingeklappte Gruppe nach: Klappt man die
// oberste eingeklappte Antwort auf, kommt die nächstältere als eingeklappte
// Vorschau hervor, ein Klick entfernt.
//
// Warum das ohne Server geht: Alle älteren Antworten stehen schon im Markup,
// bisher nur hinter einem gemeinsamen Verstecker. Hier wird je Karte die
// Sichtbarkeit gesetzt — es wird NICHTS im DOM verschoben oder angebaut.
// (Per JS angebautes Markup überlebt den nächsten Turbo-Morph nicht, #2002.)
//
// Markup (shared/_antworten_stapel):
//   <ul data-controller="antworten-nachruecken"
//       data-antworten-nachruecken-anzahl-value="7"
//       data-antworten-nachruecken-schluessel-value="task.42.replies.offen">
//     <li data-antworten-nachruecken-target="kopf"> … (7) … </li>
//     <li id="reply-…" hidden>   ← die 7 älteren, ÄLTESTE zuerst
//     …
//     <li id="reply-…">          ← die letzten zwei, wie bisher
export default class extends Controller {
  static targets = ["kopf", "beschriftung", "zaehler", "einklappen"]
  static values  = { anzahl: Number, schluessel: String }

  connect() {
    this.offen = gelesen(this.#gemerkt(), this.anzahlValue)
    this.#anwenden()
    // Ein Morph setzt das Markup auf den Server-Stand zurück (alles wieder
    // versteckt). Dasselbe Nachziehen macht der disclosure-Controller.
    this.beiRender = () => this.#anwenden()
    document.addEventListener("turbo:render", this.beiRender)
  }

  disconnect() {
    document.removeEventListener("turbo:render", this.beiRender)
  }

  // Auf das Ein-/Ausklappen EINER Antwort reagieren. Das Ereignis kommt vom
  // disclosure-Controller der Karte und blubbert bis hierher.
  geklappt(event) {
    // #2278: Nur das Klappen einer EIGENEN Karte zählt. Seit es Nebenfäden
    // gibt, steigen auch Klapp-Ereignisse aus dem Nebenfaden einer Karte (und
    // aus den Karten darin, die einen eigenen Stapel haben) bis hierher auf —
    // die dürfen den Stapel nicht nachrücken lassen.
    const karte = event.target
    if (!karte?.matches?.("[id^='reply_']") || karte.parentElement !== this.element) return

    const jetztOffen = karte.dataset.collapsed === "false"
    const neu = nachGeruecktZahl(this.anzahlValue, this.offen, {
      aeltesteSichtbar: karte === this.#aeltesteSichtbare(),
      jetztOffen
    })
    if (neu === this.offen) return
    this.offen = neu
    this.#merken()
    this.#anwenden()
  }

  // Der Zähler in der Kopfzeile: alle auf einmal, wie bisher.
  alle() {
    this.offen = this.anzahlValue
    this.#merken()
    this.#anwenden()
  }

  // #2153 R2: Der Weg zurück — wieder auf die letzten zwei zusammen.
  keine() {
    this.offen = 0
    this.#merken()
    this.#anwenden()
  }

  #aeltere() {
    return Array.from(this.element.querySelectorAll(":scope > [id^='reply_']"))
      .slice(0, this.anzahlValue)
  }

  #aeltesteSichtbare() {
    return Array.from(this.element.querySelectorAll(":scope > [id^='reply_']"))
      .find(li => !li.hidden)
  }

  #anwenden() {
    const stand = sichtbarkeit(this.anzahlValue, this.offen)
    this.#aeltere().forEach((li, i) => { li.hidden = stand.versteckt[i] })
    if (this.hasKopfTarget) this.kopfTarget.hidden = !stand.kopfSichtbar
    if (this.hasZaehlerTarget) this.zaehlerTarget.hidden = !stand.zaehlerSichtbar
    if (this.hasEinklappenTarget) {
      this.einklappenTarget.hidden = !stand.einklappenSichtbar
      // #2153 R3 (Hans): Die lange Beschriftung nur, wenn alle ausgeklappt
      // sind — dann steht daneben kein Zähler mehr, der sagt, worum es geht.
      // Solange er steht, genügt das kurze Wort.
      const schluessel = stand.zaehlerSichtbar ? "antworten.einklappen" : "antworten.einklappen_alle"
      const feld = this.einklappenTarget.querySelector("[data-wort]") || this.einklappenTarget
      if (window.t) feld.textContent = window.t(schluessel)
    }
    // Auch bei verborgener Kopfzeile nachziehen: Kommt eine neue Antwort
    // dazu, rendert der Server neu und die Zeile taucht wieder auf — mit der
    // alten Zahl darin, wenn man hier beim Verbergen aufhoert.
    if (this.hasBeschriftungTarget) {
      // Denselben i18n-Eintrag wie der Server, inklusive Einzahl/Mehrzahl.
      // window.t kennt keine Pluralregeln, deshalb hier die Auswahl.
      const schluessel = stand.kopfZahl === 1 ? "antworten.aeltere.one" : "antworten.aeltere.other"
      this.beschriftungTarget.textContent = window.t
        ? window.t(schluessel, { count: stand.kopfZahl })
        : String(stand.kopfZahl)
    }
  }

  #gemerkt() {
    try { return window.localStorage.getItem(this.schluesselValue) } catch { return null }
  }

  #merken() {
    try { window.localStorage.setItem(this.schluesselValue, String(this.offen)) } catch { /* privates Fenster */ }
  }
}
