// #378 Phase 9 (Hans, 2026-05-26): Trail-/History-/Session-Logic aus
// blade_stack_controller.js ausgelagert. Reine State-Mechanik auf den
// Controller-Properties this.trail + this.currentIndex + this.history;
// Persistenz nach localStorage (via BladeStackHistory) und
// sessionStorage. Wird als Mixin auf das Controller-Prototype
// angewendet, damit `this` weiterhin den Stack-Controller meint
// (Targets, openUuids, appendCardBare, restickify, applyHighlighting,
// syncUrl, _appendBladeAtUrl, _urlForStackId etc.). Reines Code-Move,
// kein Verhalten geaendert.
//
// Enthaltene Methoden:
//   trailBack / trailForward         — Action-Handler (1-Liner)
//   pushTrailState                   — Mutation -> neuer Trail-Eintrag
//   stepTrail                        — currentIndex anpassen + apply
//   applyTrailState                  — DOM auf trail[currentIndex] setzen
//   refreshTrailControls             — Back/Forward-Buttons + Step-Counter
//   restoreLastFromHistoryIfAny      — beim Load aus localStorage
//   snapshotToHistory                — Trail in localStorage persistieren
//   syncFromUrl                      — popstate-Handler
//   _sessionKey                      — sessionStorage-Key fuer pfad
//   _persistSession                  — sessionStorage-Write
//   _restoreSessionStackIfNeeded     — beim Connect ohne ?stack=

import { StackSnapshotSync } from "lib/stack_snapshot_sync"
import { uuidVon } from "lib/stack_reiter" // #2847 (aus immoOS #1691)
import { kartenStapelMerken } from "lib/stack_merkplatz_karte" // #2846 (aus immoOS #2309)
import { einstiegsliste, sitzungsSchluessel, dauerSchluessel, nurEinstieg, passtZurListe, listenKern,
         nenntReiter } from "lib/stack_merkplatz"

export const BladeStackTrailMixin = {
  // ─── Action-Handler ───────────────────────────────────────────────
  trailBack(event)    { event?.preventDefault(); this.stepTrail(-1) },
  trailForward(event) { event?.preventDefault(); this.stepTrail(+1) },

  // ─── Trail-Mechanik ─────────────────────────────────────────────

  // Nach jeder Mutation (Wikilink-Klick, Close, etc.): aktuellen DOM-
  // State als neuen Trail-Eintrag pushen. Wenn currentIndex < length-1,
  // wird der Forward-Teil verworfen (Browser-Verhalten).
  pushTrailState() {
    // #2847 (aus immoOS #1691): Trail-Stände sind Adress-Kennungen (mit
    // Reiter) — so tragen Verlauf und Server-Snapshot den Reiter mit.
    const state = this.openTokens()
    if (this.currentIndex < this.trail.length - 1) {
      this.trail = this.trail.slice(0, this.currentIndex + 1)
    }
    // Falls neuer State identisch zum letzten ist (z.B. closeCard
    // einer leeren Card): nicht doppelt pushen.
    const last = this.trail[this.trail.length - 1]
    if (!last || state.join(",") !== last.join(",")) {
      this.trail.push(state)
      // Trail-Länge begrenzen — älteste fliegt raus.
      const max = this.constructor.MAX_TRAIL_LENGTH
      if (this.trail.length > max) {
        this.trail = this.trail.slice(this.trail.length - max)
      }
      this.currentIndex = this.trail.length - 1
    }
    this.restickify()
    this.applyHighlighting()
    this.refreshTrailControls()
    this.syncUrl({ pushHistory: false })
  },

  // Trail-Schritt — currentIndex anpassen, DOM auf trail[currentIndex] setzen.
  async stepTrail(delta) {
    const target = this.currentIndex + delta
    if (target < 0 || target >= this.trail.length) return
    this.currentIndex = target
    await this.applyTrailState({ pushHistory: false })
    this.refreshTrailControls()
  },

  // Setzt das DOM gemäß trail[currentIndex] — entweder durch Card-
  // Append/Remove oder durch innerHTML-Reset bei größeren Sprüngen.
  // #1198: _applyingTrail gated den Mutation-Observer im Controller —
  // die hier selbst erzeugten Card-Appends sind KEINE neuen Schritte.
  async applyTrailState({ pushHistory }) {
    this._applyingTrail = true
    try {
      await this._applyTrailStateInner({ pushHistory })
    } finally {
      this._applyingTrail = false
    }
  },

  async _applyTrailStateInner({ pushHistory }) {
    const target = this.trail[this.currentIndex] || []

    // #1198 v4 (Hans): minimaler Diff statt Voll-Reset. Der alte Prefix-
    // Vergleich griff nur an den Enden — Back nach dem Schließen einer
    // MITTLEREN Card baute den ganzen Stack neu auf (alle Cards neu
    // gefetcht, Scroll/Edit-Zustand weg). Jetzt: gemeinsame Teilfolge
    // behalten (greedy, duplikatfest über fortlaufenden indexOf),
    // Überzählige entfernen, Fehlende an ihrer Position nachladen.
    const nodes = Array.from(this.containerTarget.querySelectorAll(".stack-card"))
    // #2847 (aus immoOS #1691): verglichen wird ohne Reiter-Endung — dieselbe
    // Card, anderer Reiter, bleibt stehen und bekommt unten nur den Reiter
    // eingestellt.
    const zielUuids = target.map(t => uuidVon(t))
    const keep = []
    let ti = 0
    for (const node of nodes) {
      const idx = zielUuids.indexOf(node.dataset.uuid, ti)
      if (idx !== -1) { keep.push({ node, idx }); ti = idx + 1 }
    }
    const keptNodes = new Set(keep.map(k => k.node))
    const toRemove  = nodes.filter(n => !keptNodes.has(n))
    // #593: Entwurfs-Schutz — entfernte Cards können dirty Forms tragen.
    if (toRemove.length && !this._confirmDiscardDrafts(toRemove)) return
    toRemove.forEach(n => n.remove())

    const keptIdx = new Set(keep.map(k => k.idx))
    for (let i = 0; i < target.length; i++) {
      if (keptIdx.has(i)) continue
      // Referenz: der erste behaltene Knoten HINTER der Zielposition —
      // mehrere fehlende in Folge landen der Reihe nach davor.
      const beforeNode = keep.find(k => k.idx > i)?.node || null
      await this.appendCardBare(target[i], { beforeNode })
    }
    // #2847 (aus immoOS #1691): behaltene Cards auf den Reiter des Ziel-Stands
    // stellen.
    keep.forEach(k => this._reiterAnwenden(target[k.idx]))

    this.restickify()
    this.applyHighlighting()
    this.syncUrl({ pushHistory })
  },

  refreshTrailControls() {
    const canBack = this.currentIndex > 0
    const canFwd  = this.currentIndex < this.trail.length - 1
    if (this.hasTrailBackTarget)    this.trailBackTarget.disabled    = !canBack
    if (this.hasTrailForwardTarget) this.trailForwardTarget.disabled = !canFwd
    // #1198: die Topbar-Pfeile liegen außerhalb des Stimulus-Scopes —
    // per id nachziehen (auf Seiten ohne Stack per CSS ohnehin versteckt).
    const tbBack = document.getElementById("topbar_trail_back")
    const tbFwd  = document.getElementById("topbar_trail_forward")
    if (tbBack) tbBack.disabled = !canBack
    if (tbFwd)  tbFwd.disabled  = !canFwd
    if (this.hasTrailStepTarget) {
      if (this.trail.length <= 1) {
        this.trailStepTarget.classList.add("hidden")
      } else {
        this.trailStepTarget.classList.remove("hidden")
        this.trailStepTarget.textContent = `${this.currentIndex + 1} / ${this.trail.length}`
      }
    }
  },

  // ─── localStorage-History ───────────────────────────────────────

  // Beim Page-Load ohne ?stack=…-Param: prüft localStorage und stellt
  // den letzten (jüngsten) Eintrag wieder her — der User landet
  // dort, wo er aufgehört hat.
  async restoreLastFromHistoryIfAny() {
    const latest = this.history.latest()
    if (!latest) return
    this.trail        = latest.trail.map(s => Array.from(s))
    this.currentIndex = latest.current
    await this.applyTrailState({ pushHistory: false })
    this.refreshTrailControls()
  },

  // Snapshot des aktuellen Trails. Persistenz-Logik (dedupe, pinned,
  // trim) lebt im BladeStackHistory-Helper — dieser Controller weiss
  // nur, dass es einen Snapshot-Aufruf gibt.
  snapshotToHistory() {
    const entry = this.history?.snapshot({ trail: this.trail, current: this.currentIndex })
    // #816: Snapshot zum Server spiegeln (fire-and-forget; offline egal —
    // beim nächsten Drawer-Öffnen gewinnt ohnehin die Server-Liste).
    // #2368: die Seite aus connect(), nicht window.location — beim
    // disconnect nach einem Turbo-Besuch steht dort schon die NEUE Seite.
    if (entry) StackSnapshotSync.pushSnapshot(this._effectiveHistoryKey(), entry, this._seitenPfad || window.location.pathname)
  },

  // popstate (Browser-Back/Forward zwischen großen Stack-Wechseln):
  // Trail wird komplett zurückgesetzt auf URL-State.
  async syncFromUrl() {
    const url = new URL(window.location.href)
    const raw = url.searchParams.get("stack") || ""
    // #2847 (aus immoOS #1691): Adress-Kennungen mit Reiter — appendCardBare
    // holt ohne und stellt den Reiter danach ein.
    const uuids = raw.split(",").map(s => s.trim()).filter(Boolean)
    this.snapshotToHistory()
    this.containerTarget.innerHTML = ""
    for (const uuid of uuids) await this.appendCardBare(uuid)
    this.trail        = uuids.length ? [uuids] : []
    this.currentIndex = uuids.length ? 0 : -1
    // #434 (Hans, 2026-06-01): erstes Blade kann sich beim popstate aendern
    // -> History-Bucket nachziehen (siehe _rekeyHistory im Controller).
    this._rekeyHistory?.()
    this.restickify()
    this.applyHighlighting()
    this.refreshTrailControls()
  },

  // ─── sessionStorage-Persistenz ───────────────────────────────────

  // #1850 (aus immoOS #1744, Hans): „Wenn ich die Personenliste öffne und
  // einige Personencards aufrufe, wird dieser Stack nicht erinnert." Zwei
  // Ursachen:
  //   (1) Der Sidebar-Eintrag öffnet `?stack=list:persons` — eine Adresse MIT
  //       Stapel gewann immer, der gemerkte Stand kam nie zurück.
  //   (2) „Wissen" und „Personen" liegen beide unter /knowledge_items und
  //       teilten sich damit EINEN Merkplatz.
  // Deshalb merkt sich jetzt jede EINSTIEGSLISTE ihren eigenen Stapel:
  // Schlüssel `stack.<pfad>@<liste>`. Der alte Schlüssel je Pfad bleibt als
  // Rückfall (Stapel ohne Liste vorn, ältere Stände).
  _einstiegsliste(ids) { return einstiegsliste(ids) },
  _sessionKey(liste = null) { return sitzungsSchluessel(window.location.pathname, liste) },
  // #434 (Hans, 2026-06-01): Parallel-Key in localStorage, damit der letzte
  // Stack einen Browser-Neustart uebersteht (sessionStorage wird beim
  // Schliessen geleert -> bisher war der Stack "am naechsten Tag" weg).
  _lastStackKey(liste = null) { return dauerSchluessel(window.location.pathname, liste) },

  // #1850 (aus immoOS #1744): Nennt die Adresse NUR eine Einstiegsliste
  // (`?stack=list:persons`), ist sie ein Einstieg — dann den gemerkten Stapel
  // dieser Liste holen, statt die Adresse gewinnen zu lassen.
  _nurEinstieg(urlStack) { return nurEinstieg(urlStack) },


  _persistSession(uuids) {
    const val = uuids.join(",")
    // Beim LEEREN gibt es keine Einstiegsliste mehr — dann die des bisherigen
    // Standes nehmen, sonst bliebe ihr Merkplatz stehen und brächte den eben
    // geschlossenen Stapel beim nächsten Öffnen zurück. (Diesen Randfall
    // räumt die Fork-Fassung nicht; der Test unten hält ihn fest.)
    const liste = this._einstiegsliste(uuids) ||
                  (uuids.length ? null : this._einstiegsliste(String(this._gemerkterStand(null) || "").split(",")))
    const schluessel = [ [ this._sessionKey(), this._lastStackKey() ] ]
    if (liste) schluessel.push([ this._sessionKey(liste), this._lastStackKey(liste) ])
    for (const [ sitzung, dauerhaft ] of schluessel) {
      try {
        if (uuids.length) sessionStorage.setItem(sitzung, val)
        else              sessionStorage.removeItem(sitzung)
      } catch (_) { /* sessionStorage might be unavailable — silent */ }
      // #434: zusaetzlich persistent (localStorage) fuer den Neustart-Restore.
      try {
        if (uuids.length) localStorage.setItem(dauerhaft, val)
        else              localStorage.removeItem(dauerhaft)
      } catch (_) { /* silent */ }
    }
    // #2846 (aus immoOS #2309): Beginnt der Stapel mit einer einzelnen Card,
    // merkt er sich auch unter ihr — der Zuletzt-Eintrag dieser Card holt ihn
    // zurück.
    // #2847: Der Reiter gehört nicht zur Card (lib/stack_reiter, aus immoOS
    // #1691) — die Eingangs-Card wird ohne ihn gemerkt.
    kartenStapelMerken(uuids, (schluessel, wert, art) => {
      try { (art === "sitzung" ? sessionStorage : localStorage).setItem(schluessel, wert) } catch (_) { /* silent */ }
    }, uuidVon)
  },

  // #1850 (aus immoOS #1744): der gemerkte Stand zu einer Einstiegsliste —
  // erst ihr eigener Merkplatz, dann (ältere Stände) der Platz des Pfads, aber
  // nur, wenn der mit derselben Liste beginnt. Sonst holte „Wissen" den
  // Personen-Stapel.
  _gemerkterStand(liste) {
    const lies = (k) => {
      let v = null
      try { v = sessionStorage.getItem(k) } catch (_) { /* silent */ }
      if (!v) { try { v = localStorage.getItem(k) } catch (_) { /* silent */ } }
      return v
    }
    if (liste) {
      // #1927: Der Schlüssel steht auf dem KERN der Liste — jeder Reiter
      // derselben Themen-Card findet damit denselben Stapel.
      const eigen = lies(this._sessionKey(liste)) || lies(this._lastStackKey(liste))
      if (eigen) return eigen
      const alt = lies(this._sessionKey()) || lies(this._lastStackKey())
      return passtZurListe(alt, liste) ? alt : null
    }
    return lies(this._sessionKey()) || lies(this._lastStackKey())
  },

  // #265: beim Connect ohne ?stack=-Param den gespeicherten Stand
  // restaurieren — fehlende Cards einfach via _appendBladeAtUrl
  // hinten anhaengen. Wenn die Server-Page schon eine Default-Card
  // gerendert hat (z.B. list:dashboard), bleibt die stehen; die
  // anderen Cards aus der Session kommen einfach dahinter.
  async _restoreSessionStackIfNeeded() {
    const url = new URL(window.location.href)
    const urlStack = url.searchParams.get("stack")
    // Explizite URL gewinnt — außer sie nennt nur die Einstiegsliste (#1850,
    // aus immoOS #1744).
    const einstieg = urlStack ? this._nurEinstieg(urlStack) : null
    if (urlStack && !einstieg) return
    // #434 (Hans, 2026-06-01): nach einem Browser-Neustart ist sessionStorage
    // leer — _gemerkterStand liest dann aus localStorage.
    const liste = einstieg || this._einstiegsliste(this.openUuids())
    const saved = this._gemerkterStand(liste)
    if (!saved) return
    const ids = saved.split(",").map(s => s.trim()).filter(Boolean)
    if (!ids.length) return

    // #1918 (Hans): Der gemerkte Stand kann mit einer ANDEREN Reiter-Variante
    // derselben Themen-Liste beginnen als die, die der Server gerendert hat —
    // `…:knowledge` gegen `…` (Aufgaben). Dann ist es dieselbe Liste in einem
    // anderen Reiter: die gerenderte Card gegen sie TAUSCHEN. Würde man sie
    // bloß anhängen, stünden zwei Listen-Cards desselben Themas im Stapel.
    //
    // #1927 (Hans): „definierend ist nur die Card, nicht der Reiter." Welcher
    // Reiter gezeigt wird, hängt daher daran, wer ihn genannt hat:
    //   • Die ADRESSE nennt einen (`?stack=list:topic:x:knowledge`) → der
    //     bleibt stehen, und der gemerkte Listen-Eintrag gilt als erledigt.
    //     Die übrigen Cards kommen trotzdem zurück — derselbe Stapel.
    //   • Sie nennt keinen (`/topics/x` rendert den Vorgabe-Reiter) → der
    //     gemerkte Reiter gewinnt, die gerenderte Card wird getauscht (#1918).
    //
    // #2847 (aus immoOS #1691): Trägt eine Liste ihren Reiter hinter dem Punkt
    // (`list:time_entries.task`), ist es dieselbe Card — nichts zu tauschen;
    // den gemerkten Reiter stellt `_reiterAnwenden` unten ein.
    const gemerkteListe = this._einstiegsliste(ids)
    if (gemerkteListe && liste && gemerkteListe !== liste &&
        listenKern(gemerkteListe) === listenKern(liste)) {
      if (nenntReiter(einstieg)) {
        ids[ids.indexOf(gemerkteListe)] = liste
      } else if (uuidVon(gemerkteListe) !== uuidVon(liste)) {
        const vorhanden = this.cardForUuid(liste)
        if (vorhanden) await this._tauscheCardInhalt(vorhanden, gemerkteListe)
      }
    }

    // Nach einem möglichen Tausch neu lesen.
    // #2847 (aus immoOS #1691): gemerkt ist die Adress-Kennung (mit Reiter);
    // geholt wird ohne, der Reiter wird danach eingestellt — auch bei schon
    // offenen Cards.
    const open = new Set(this.openUuids())
    ids.filter(id => open.has(uuidVon(id))).forEach(id => this._reiterAnwenden(id))
    const fehlend = ids.filter(id => !open.has(uuidVon(id)))
                       .map(id => ({ id, url: this._urlForStackId(id) }))
                       .filter(e => e.url)
    if (!fehlend.length) return

    // #1992 S1 (Hans: „wird der Stack nach und nach aufgebaut"): Hier stand
    // eine Schleife, die nach JEDER Karte auf die nächste wartete — eine
    // Anfrage nach der anderen, und dazwischen jedes Mal die volle
    // Layout-Arbeit (Sticky, Zähler, Auto-Einklappen, Scrollen). Gemessen auf
    // der Prod-Instanz: eine Aufgaben-Card kostet im Median 116 ms über HTTP,
    // ein Stapel hat im Mittel 6 Karten — also rund 0,8 s, in denen sichtbar
    // eine nach der anderen erscheint.
    //
    // Jetzt werden alle gleichzeitig geholt und danach in EINEM Zug
    // eingesetzt. Der Server verträgt das (4 Arbeiter × 3 Fäden), und über
    // HTTP/2 gibt es im Browser kein Sechser-Limit mehr.
    //
    // Die Reihenfolge bleibt die des gemerkten Stapels, nicht die der
    // Antworten — `Promise.all` liefert in der Reihenfolge der Eingaben.
    //
    // Eingesetzt wird SYNCHRON in einem Durchlauf: Der MutationObserver des
    // Stapels fasst die Änderungen dann zu EINEM Rückruf zusammen und macht
    // Sticky, Zähler, Hervorhebung, Trail und Scrollen einmal statt N-mal.
    // Genau deshalb steht hier `_kartenHtmlAnhaengen` und nicht
    // `_appendBladeAtUrl`: Letzteres bricht nach jeder Karte um.
    const geladen = await Promise.all(fehlend.map(({ id, url }) =>
      fetch(url, { headers: { "Accept": "text/html" } })
        .then(res => res.ok ? res.text() : null)
        .catch(e => { console.warn("session-restore: failed for", id, e); return null })
    ))

    geladen.forEach((html, i) => {
      if (!html) return
      const { nodes, card } = this._parseCardHtml(html)
      if (!card) return
      // Eine schon offene Karte kann es hier nicht mehr geben (oben
      // herausgefiltert); doppelte Kennungen fängt _uniquifyCardId ab.
      this.containerTarget.querySelectorAll(":scope > p").forEach(el => el.remove())
      this._kartenHtmlAnhaengen(nodes, card)
      this._reiterAnwenden(fehlend[i].id) // #2847 (aus immoOS #1691)
    })
  }
}
