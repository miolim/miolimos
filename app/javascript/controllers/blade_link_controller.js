import { Controller } from "@hotwired/stimulus"
import { stackVorhanden, istMobil } from "lib/blade_stack_present"
import { ohneModifier, oeffnungsart } from "lib/blade_open_menu"
import { BladeStackRoutes } from "lib/blade_stack_routes"
import { adresseMitStapel } from "lib/stack_merkplatz"
import { adresseMitKartenStapel } from "lib/stack_merkplatz_karte" // #2846 (aus immoOS #2309)
import { uuidVon } from "lib/stack_reiter" // #2847 (aus immoOS #1691)

// #163 Phase 4: Generischer „append-to-stack"-Trigger fuer Elemente
// AUSSERHALB des blade-stack-DOM-Teilbaums (insbesondere die Sidebar).
// Dispatched ein globales `blade-stack:append`-Event mit
// { kind, id }, das der blade_stack_controller auf window aufnimmt.
//
// Verwendung an einem <button>/<a>:
//   data-controller="blade-link"
//   data-blade-link-kind-value="topic"    // oder "task", "source"
//   data-blade-link-id-value="<slug-or-id>"
//   data-action="click->blade-link#append"
export default class extends Controller {
  static values = { kind: String, id: String, anchor: String, mode: String, nurModifier: Boolean }

  // #1642 (Hans): EIN Modifier statt drei Kombinationen — Umschalt+Klick
  // oeffnet das Menue (lib/blade_open_menu), das die Oeffnungsart abfragt.
  // Die Alt-Kombinationen aus #1509 entfallen; Alt+Klick wirkt jetzt wie ein
  // schlichter Klick. Cmd/Strg gehoert weiter dem Browser.
  //
  //   Klick            ersetzt alles rechts der aufrufenden Card
  //   Umschalt+Klick   Menue: rechts ersetzen · links · rechts · ans Ende
  //   ist die Card schon offen: springen, egal was gedrueckt ist
  //
  // #2054: Auf dem Handy haengt der schlichte Tipp an, statt zu ersetzen —
  // dort gibt es keine Modifier, und eine weggeworfene Karte faellt nicht
  // auf, weil ohnehin nur eine im Bild steht. Die Regel selbst steht in
  // lib/blade_open_menu (grundart).
  //
  // Der frühere Wrapper `static grundart` ist entfallen: Er reichte nur
  // durch, rief niemand, und seit #2054 haette er die Handy-Regel
  // stillschweigend uebergangen.

  async append(event) {
    // #163 Phase 6c: wenn die aktuelle Seite KEINEN blade-stack hat
    // (body hat dann die has-blade-stack-Klasse NICHT), lassen wir das
    // Default-Browser-Verhalten weiterlaufen — d.h. <a href="...">
    // navigiert normal, der Klick zaehlt nicht als Append-Trigger.
    // Damit kann tasks/_row.html.erb generell blade-link verwenden, und
    // auf Seiten ohne Stack faellt es auf full-page-Navigation zurueck.
    // #1496 (aus immoos #1302): die TATSACHE fragen, nicht den Merker —
    // die Body-Klasse kann eine sich trennende Alt-Instanz entfernt haben,
    // waehrend der Stapel steht.
    if (!stackVorhanden()) return
    // #1509: Cmd/Strg gehoert dem Browser — bei gedrueckter Taste fassen wir
    // den Klick gar nicht erst an, dann macht er sein Uebliches.
    if (event.metaKey || event.ctrlKey) return
    // #1509 Nachtrag (Hans): „Dann die Modifier fuer den Mausklick auf die
    // Sidebar uebertragen." Die Seitenleiste ist eine NAVIGATIONS-Liste: Ein
    // schlichter Klick soll dort weiter zur Seite fuehren, wie er es immer
    // getan hat. Nur mit gedrueckter Taste wird die Zeile zum Card-Aufruf.
    // Deshalb faellt „ersetzen" hier durch — ohne preventDefault, damit der
    // Link seine normale Navigation behaelt.
    // #2054: Hier zaehlt NUR, ob ein Modifier gedrueckt ist — nicht, was ein
    // schlichter Klick oeffnen wuerde. Seit die Grundart auf dem Handy
    // „rechts" ist, waere `grundart(...) === "ersetzen"` dort nie wahr
    // gewesen: Die Seitenleisten-Zeile haette ihrem Link nicht mehr folgen
    // koennen, sondern haette eine Card angehaengt.
    if (this.nurModifierValue && ohneModifier(event)) {
      this._stapelInDieAdresse(event.currentTarget)
      return
    }
    event.preventDefault()
    event.stopPropagation()
    if (!this.kindValue || !this.idValue) return
    // #1642: Bei Umschalt fragt das Menue erst, wohin. Abbruch (Escape,
    // Klick daneben) heisst: nichts tun.
    //
    // `currentTarget` NACH einem await ist null — das ausloesende Element
    // deshalb vorher festhalten.
    const ausloeser = event.currentTarget
    const art = this.modeValue === "append_to_substack" ? "rechts" : await oeffnungsart(event, { mobil: istMobil() })
    if (!art || art === "browser") return
    // #163 Phase 6b: wenn der Klick AUS einer Listen-Blade kommt,
    // signalisieren wir das im Event-Detail; der blade-stack-Controller
    // collapsed dann die Source-Card.
    const sourceList = ausloeser?.closest("article.stack-card[data-uuid^='list:']")
    window.dispatchEvent(new CustomEvent("blade-stack:append", {
      detail: {
        kind: this.kindValue,
        id: this.idValue,
        // #218: optionaler Anchor — z.B. "task_comment_354", damit das
        // blade-stack nach dem Append zur entsprechenden Stelle im
        // Card-Body scrollt.
        anchor: this.anchorValue || null,
        sourceListId: sourceList?.id || null,
        // #224 6f-2 cleanup: mode-Override. Default-Klick aus einer
        // Listen-Blade ist REPLACE_SUBSTACK; ein Plus-Icon kann hier
        // explizit "append_to_substack" anfordern.
        mode: this.modeValue || null,
        // #1509: Die Oeffnungsart kommt aus dem KLICK, nicht aus der Herkunft
        // des Elements. Ein Plus an einer Zeile bleibt „ergaenze rechts" —
        // es IST der Modifier fuer Finger.
        oeffnen: art,
        // #1509: Anker ist die aufrufende CARD — egal ob Liste oder Detail.
        quelleId: ausloeser?.closest("article.stack-card")?.id || null
      }
    }))
  }

  // #1992 V1 (Hans): Ein schlichter Klick auf einen Listen-Eintrag der
  // Seitenleiste navigiert auf den nackten Pfad — und dort beginnt alles von
  // vorn: Der Server rendert nur die Einstiegs-Card, den gemerkten Stapel
  // holt der Client danach Karte für Karte nach. Trägt die Adresse den
  // gemerkten Stapel, liefert der Server alles in EINEM Aufruf, und sie ist
  // wieder dieselbe wie beim Verlassen (woran alles hängt, was der Browser
  // an Seiten vorhält).
  //
  // #1992 V2: Dasselbe schon BEIM ZEIGEN, nicht erst im Klick. Turbo 8 holt
  // die Zielseite bei Hover vorab (`data-turbo-prefetch`, Vorgabe) — stand da
  // noch der nackte Pfad, holte es die falsche Seite, und der Klick fing von
  // vorn an. Gemessen im Browser: Karte sichtbar nach 414 ms (Adresse erst im
  // Klick) gegen 230 ms (Adresse schon beim Zeigen).
  //
  // Jedes Mal aus dem URSPRÜNGLICHEN Pfad gerechnet: Der gemerkte Stapel kann
  // sich ändern, solange die Seite offen ist, und eine einmal geschriebene
  // Adresse würde sonst veralten.
  vorbereiten(event) {
    const a = event.currentTarget
    if (!a?.href) return
    if (!a.dataset.bladeLinkPfad) a.dataset.bladeLinkPfad = a.getAttribute("href")
    this._stapelInDieAdresse(a, a.dataset.bladeLinkPfad)
  }

  // Die Adresse wird IM Klick umgeschrieben — der Browser (und Turbo) liest
  // sie erst, nachdem dieser Rückruf zurück ist. Listen-Einträge holen den
  // Stapel ihrer Liste; seit #2846 (aus immoOS #2309) holt auch eine einzelne Card den
  // Stapel, der mit ihr begann.
  _stapelInDieAdresse(ausloeser, pfad = null) {
    if (!ausloeser?.href) return
    const eintrag = BladeStackRoutes.forKind(this.kindValue, this.idValue,
      { cardUrlTemplate: null })
    const liste = eintrag?.stackId
    if (!liste) return
    // Sitzungsspeicher zuerst, dann der dauerhafte — dieselbe Reihenfolge wie
    // beim Wiederherstellen (#434: nach einem Browser-Neustart ist der
    // Sitzungsspeicher leer).
    const lies = (k) => {
      try { const v = sessionStorage.getItem(k); if (v) return v } catch (_) { /* silent */ }
      try { return localStorage.getItem(k) } catch (_) { return null }
    }
    const quelle = pfad || ausloeser.dataset.bladeLinkPfad || ausloeser.getAttribute("href")
    // #2846 (aus immoOS #2309): Eine einzelne Card (Zuletzt-Listen, Angeheftetes) holt den
    // Stapel, der mit ihr begann (lib/stack_merkplatz_karte).
    const neu = liste.startsWith("list:") ? adresseMitStapel(quelle, liste, lies)
                                          : adresseMitKartenStapel(quelle, liste, lies, uuidVon)
    if (neu && neu !== ausloeser.getAttribute("href")) ausloeser.setAttribute("href", neu)
  }
}
