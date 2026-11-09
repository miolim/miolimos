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
  static targets = ["kopf", "beschriftung", "zaehler", "einklappen", "texte"]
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
    if (neu !== this.offen) {
      this.offen = neu
      this.#merken()
    }
    // #2290: auch ohne Nachrücken neu anwenden — ob „einklappen" zu sehen
    // ist, hängt jetzt auch davon ab, ob Texte aufgeklappt sind.
    this.#anwenden()
  }

  // Der Zähler in der Kopfzeile: alle auf einmal, wie bisher.
  alle() {
    this.offen = this.anzahlValue
    this.#merken()
    this.#anwenden()
  }

  // #2153 R2: Der Weg zurück — wieder auf die letzten zwei zusammen.
  // #2290 (Hans): „‚einklappen' setzt die angezeigten Texte zurück" — dazu
  // auch die Texte wieder zu, bis auf den der letzten Antwort.
  keine() {
    this.offen = 0
    this.#merken()
    const karten = this.#karten()
    karten.slice(0, -1).forEach(li => this.#klappen(li, false))
    this.#anwenden()
  }

  // #2290 (Hans): „Klick auf ‚Texte anzeigen' zeigt nur die Texte der
  // Antworten an, die gerade ausgeklappt sind." Gemeint sind die SICHTBAREN
  // Karten; ihr Zustand wird wie beim Einzelklick gemerkt (disclosure-
  // Schlüssel je Antwort), überlebt also Neuladen und Live-Updates.
  texte() {
    this.#karten().filter(li => !li.hidden).forEach(li => this.#klappen(li, true))
    this.#anwenden()
  }

  #karten() {
    return Array.from(this.element.querySelectorAll(":scope > [id^='reply_']"))
  }

  #klappen(li, offen) {
    const klapp = this.application.getControllerForElementAndIdentifier(li, "disclosure")
    if (!klapp) return
    if (offen) klapp.expand()
    else klapp.collapseIfOpen()
    if (klapp.hasStorageKeyValue) {
      try { localStorage.setItem(klapp.storageKeyValue, String(!offen)) } catch { /* privat */ }
    }
  }

  // Ist bei einer sichtbaren Karte (außer der letzten) der Text offen?
  #texteOffen() {
    return this.#karten().slice(0, -1).some(li => !li.hidden && li.dataset.collapsed === "false")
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
    // #2290: Die Zeile steht ab zwei Antworten — auch ohne ältere, denn dann
    // trägt sie „Texte anzeigen". „einklappen" auch, sobald Texte offen sind.
    const texteOffen = this.#texteOffen()
    if (this.hasKopfTarget) this.kopfTarget.hidden = !(stand.kopfSichtbar || this.#karten().length >= 2)
    if (this.hasZaehlerTarget) this.zaehlerTarget.hidden = !stand.zaehlerSichtbar
    if (this.hasEinklappenTarget) {
      this.einklappenTarget.hidden = !(stand.einklappenSichtbar || texteOffen)
      // #2153 R3 (Hans): Die lange Beschriftung nur, wenn alle ausgeklappt
      // sind — dann steht daneben kein Zähler mehr, der sagt, worum es geht.
      // Solange er steht, genügt das kurze Wort.
      // #2290: Gibt es keine älteren Antworten, klappt es nur Texte zu.
      const schluessel = stand.zaehlerSichtbar ? "antworten.einklappen"
        : (this.anzahlValue > 0 ? "antworten.einklappen_alle" : "antworten.texte_einklappen")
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
