import { Controller } from "@hotwired/stimulus"
import { sichtbarkeit, nachGeruecktZahl, gelesen, stufe, naechsterOffen, DREHUNG } from "lib/antworten_nachruecken"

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
  static targets = ["kopf", "beschriftung", "zaehler", "chevron", "texte"]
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
    // Auch ohne Nachrücken neu anwenden: die Kopfzeile zieht die Stufe des
    // Chevrons nach (#2699).
    this.#anwenden()
  }

  // #2699 (Hans): Das Chevron schaltet durch — zu → alle → zu (halb → alle).
  // Vorher zwei Schalter, der Zähler holte alle hervor und „einklappen"
  // schnurrte zusammen. Zurück auf zu klappt wie dort (#2290) auch die
  // Texte wieder zu, bis auf den der letzten Antwort.
  durchschalten() {
    this.offen = naechsterOffen(this.anzahlValue, this.offen)
    this.#merken()
    if (this.offen === 0) this.#karten().slice(0, -1).forEach(li => this.#klappen(li, false))
    this.#anwenden()
  }

  // Alle älteren heraus — ohne Durchschalten. Aufrufer ist lib/freilegen
  // (#2321 R1: Sprung „zur Antwort" auf eine Antwort im Stapel). #2699 hatte
  // die Methode mit dem alten Zähler-Knopf entfernt; der Sprung warf danach
  // einen TypeError und ließ den Antworten-Bereich zu (Systemtest
  // nebenfaeden_card_2321, gefunden beim Release #2842).
  alle() {
    this.offen = this.anzahlValue
    this.#merken()
    this.#anwenden()
  }

  // #2699: „Texte einklappen" — alle bis auf die letzte Antwort zu; die
  // herausgeholten Karten bleiben stehen.
  texteZu() {
    this.#karten().slice(0, -1).forEach(li => this.#klappen(li, false))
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
    // trägt sie die Text-Schalter.
    if (this.hasKopfTarget) this.kopfTarget.hidden = !(stand.kopfSichtbar || this.#karten().length >= 2)
    // #2699: Das Chevron gibt es, sobald es ältere gibt — auch wenn alle
    // heraus sind, denn dann ist es der Weg zurück.
    if (this.hasZaehlerTarget) this.zaehlerTarget.hidden = this.anzahlValue === 0
    if (this.hasChevronTarget) this.chevronTarget.style.transform = DREHUNG[stufe(this.anzahlValue, this.offen)]
    // Auch bei verborgener Kopfzeile nachziehen: Kommt eine neue Antwort
    // dazu, rendert der Server neu und die Zeile taucht wieder auf — mit der
    // alten Zahl darin, wenn man hier beim Verbergen aufhoert.
    if (this.hasBeschriftungTarget) {
      // Denselben i18n-Eintrag wie der Server, inklusive Einzahl/Mehrzahl.
      // window.t kennt keine Pluralregeln, deshalb hier die Auswahl.
      // #2699: „Wenn nicht alle ausgeklappt sind, wird die Anzahl der
      // älteren Antworten angezeigt" — sind alle heraus, ohne Zahl.
      const schluessel = stand.kopfZahl === 0 ? "antworten.aeltere_alle"
        : (stand.kopfZahl === 1 ? "antworten.aeltere.one" : "antworten.aeltere.other")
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
