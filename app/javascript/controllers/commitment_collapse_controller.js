import { Controller } from "@hotwired/stimulus"

// #175: Wann-Icons-Reihe in der Aufgaben-Liste. Sichtbar ist nur das AKTIVE
// Icon; ein Klick darauf klappt die anderen drei aus, ein zweiter klappt sie
// wieder ein.
//
// Markup:
//   <span data-controller="commitment-collapse"
//         class="inline-flex items-center gap-0.5">
//     <button data-action="click->commitment-collapse#toggle">…</button>
//     <form  data-commitment-collapse-target="inactive">…</form>
//     <form  data-commitment-collapse-target="inactive">…</form>
//     <form  data-commitment-collapse-target="inactive">…</form>
//   </span>
//
// #2111 R2 (Hans, 27.10.2026): „In der Liste werden jetzt alle Symbole für
// Wann angezeigt, also vier Symbole. Vorher wurde nur das jeweils aktive
// Symbol angezeigt … Das bitte wieder so machen, dass nur ein Symbol
// angezeigt wird."
//
// Vorher hing die Entscheidung an der ZEILENBREITE: unter 600 px nur das
// aktive Icon, darüber alle vier. Kaputt war daran nichts — die Schwelle lief
// nur genau durch Hans' Arbeitsbreite. Auf Prod gemessen, dieselbe Liste:
//
//   Fenster 780 px → Zeile 607 px → 4 Symbole   (7 px über der Schwelle)
//   Fenster 660 px → Zeile 624 px → 4 Symbole
//   Fenster 560 px → Zeile 524 px → 1 Symbol
//
// Eine Schwelle, die sieben Pixel neben der tatsächlichen Arbeitsbreite
// liegt, ist keine Regel, sondern ein Münzwurf. Deshalb fällt die
// Breitenregel ganz weg: eingeklappt ist jetzt der Zustand, nicht ein
// Sonderfall für schmale Spalten.
//
// Nebeneffekt, ausdrücklich erwünscht: Der ResizeObserver entfällt. In der
// Hauptliste mit „Erledigte anzeigen" (1.860 Zeilen) waren das 1.860
// Beobachter, die bei jeder Breitenänderung alle liefen — in #2111 R1 ist
// genau daran eine Blindspalte gescheitert (6,9 s blockierter Hauptthread).
export default class extends Controller {
  static targets = ["inactive"]

  connect() {
    this.expanded = false
    this.apply()
  }

  toggle(event) {
    // Das aktive Icon ist ein `button` ohne eigenes Submit-Ziel — ohne
    // preventDefault würde es in einem umgebenden Formular trotzdem senden.
    event?.preventDefault()
    this.expanded = !this.expanded
    this.apply()
  }

  apply() {
    this.inactiveTargets.forEach(el => {
      el.style.display = this.expanded ? "" : "none"
    })
  }
}
