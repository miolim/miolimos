// #1916 (Hans): Die Tastenmarke am Rücken jeder Card — die Zahl bzw. der
// Buchstabe, mit dem man sie fokussiert.
//
// Warum clientseitig: Der Server rendert eine Card einzeln und weiß nicht, an
// welcher Stelle im Stapel sie landet. Und die Stelle ändert sich ohnehin bei
// jedem Öffnen und Schließen — die Marke muss also nach jedem Layout
// nachgezogen werden. Dasselbe Muster wie der Instanz-Zähler (#320) und das
// Hover-Kreuz am Rücken-Icon (#289).
//
// Hans wollte die Marke an der Stelle des Kopier-Knopfes, weil sie dort keinen
// zusätzlichen Platz braucht: „Die Funktion des Link-Kopierens hängt dann an
// der Zahl/Buchstabe." Und: „Beim Drüberfahren kann das Kopier-Icon
// erscheinen." Genau so — im Ruhezustand die Marke, bei Hover das Symbol.
//
// Enthaltene Methoden:
//   _tastenmarkenSetzen — Marken aller Rücken nachziehen (aus restickify)
//   _tastenBeschriftung — echte Tastenbeschriftung des Layouts, wenn ermittelbar

import { markeFuerIndex, TASTEN_CODES } from "lib/stack_tastenmarken"

export const BladeStackTastenmarkenMixin = {
  _tastenmarkenSetzen() {
    if (!this.hasContainerTarget) return
    const karten = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
    const an = this.tastenmarkenAktiv?.() && this._isDesktop?.()

    karten.forEach((karte, i) => {
      const knopf = karte.querySelector(".stack-spine .blade-copy")
      if (!knopf) return
      const symbol = knopf.querySelector("[data-blade-copy-icon]")
      let marke = knopf.querySelector("[data-blade-tastenmarke]")

      // Aus, oder jenseits der Reihe: nur das Kopier-Symbol, wie bisher.
      const text = an ? (this._tastenBeschriftung(i) ?? markeFuerIndex(i)) : null
      if (text == null) {
        marke?.remove()
        symbol?.classList.remove("opacity-0", "group-hover/marke:opacity-100")
        return
      }

      if (!marke) {
        marke = document.createElement("span")
        marke.dataset.bladeTastenmarke = "1"
        // Sieht aus wie eine Tastenkappe und liegt genau über dem Symbol.
        marke.className = "absolute inset-0 flex items-center justify-center " +
          "text-[10px] leading-none font-semibold tabular-nums " +
          "text-slate-500 bg-slate-200/70 rounded-sm " +
          "transition-opacity group-hover/marke:opacity-0"
        marke.setAttribute("aria-hidden", "true")
        knopf.appendChild(marke)
      }
      if (marke.textContent !== text) marke.textContent = text

      // Das Symbol tritt erst beim Darüberfahren hervor.
      symbol?.classList.add("opacity-0", "group-hover/marke:opacity-100")

      // Der Tooltip nennt beides — die Marke allein sagt nicht, dass ein Klick
      // den Link kopiert.
      const grund = knopf.dataset.titelOhneTaste ||
                    (knopf.dataset.titelOhneTaste = knopf.getAttribute("title") || "")
      const mitTaste = window.t?.("blade_stack.tastenmarke_titel", { taste: text, titel: grund })
      knopf.setAttribute("title", mitTaste || `${text} · ${grund}`)
    })
  },

  // Welche Beschriftung trägt die Taste auf DIESER Tastatur?
  //
  // `lib/stack_tastenmarken.js` kennt nur die deutsche Reihe als Rückfall; die
  // Lage der Taste ist überall dieselbe, das aufgedruckte Zeichen nicht (auf
  // einer US-Tastatur steht an der Stelle des `z` ein `y`). Der Browser kann
  // die echte Belegung nennen — allerdings nur Chromium-basierte. Die Abfrage
  // ist asynchron, deshalb einmalig im Hintergrund und gemerkt; bis sie da
  // ist, gilt der Rückfall.
  _tastenBeschriftung(index) {
    if (this._tastenLayout === undefined) {
      this._tastenLayout = null
      navigator.keyboard?.getLayoutMap?.().then(map => {
        this._tastenLayout = TASTEN_CODES.map(code => map.get(code) || null)
        // Mit der echten Belegung noch einmal zeichnen.
        this._tastenmarkenSetzen()
      }).catch(() => { this._tastenLayout = null })
    }
    const zeichen = this._tastenLayout?.[index]
    return zeichen ? zeichen.toLowerCase() : null
  }
}
