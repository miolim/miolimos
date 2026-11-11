// #2321 R1 (Hans): „zur Antwort" muss die Antwort freilegen, wenn der
// Antworten-Bereich zu ist, sie im Stapel älterer Antworten liegt oder selbst
// zugeklappt ist. Läuft ohne DOM — Elemente sind Attrappen.
import { test } from "node:test"
import assert from "node:assert/strict"
import { freilegen } from "../../app/javascript/lib/freilegen.js"

function klassen(start = []) {
  const s = new Set(start)
  return { contains: (k) => s.has(k), toggle: (k) => (s.has(k) ? s.delete(k) : s.add(k)) }
}

// Ein Knoten: id, controller (data-controller), hidden, parent.
function knoten({ id = "", controller = "", hidden = false, parent = null } = {}) {
  const el = {
    nodeType: 1, id, hidden, parentElement: parent, controller,
    matches(sel) {
      if (sel === "[id^='reply_']") return id.startsWith("reply_")
      const m = sel.match(/^\[data-controller~='(.+)'\]$/)
      return !!m && controller.split(" ").includes(m[1])
    },
    closest(sel) { return this.matches(sel) ? this : parent?.closest(sel) ?? null },
    contains(other) { for (let n = other; n; n = n.parentElement) if (n === this) return true; return false }
  }
  return el
}

// Seite: Bereich (zu) > Stapel > Antwort (versteckt, zu) > Inhalt > Stelle
function seite({ bereichZu = true, versteckt = true, karteZu = true } = {}) {
  const bereich = knoten({ controller: "disclosure reply-search" })
  const bereichInhalt = knoten({ parent: bereich })
  const stapel = knoten({ controller: "antworten-nachruecken", parent: bereichInhalt })
  const karte = knoten({ id: "reply_abc", controller: "disclosure nebenfaden", hidden: versteckt, parent: stapel })
  const kopf = knoten({ parent: karte })
  const inhalt = knoten({ parent: karte })
  const stelle = knoten({ id: "ab12cd34", parent: inhalt })

  const geklappt = new Map()
  const klapp = (el, inhaltEl, zu) => {
    const k = klassen(zu ? ["hidden"] : [])
    const c = { contentTarget: { classList: k, contains: (o) => inhaltEl.contains(o) },
                hasContentTarget: true, aufgeklappt: 0,
                expand() { if (k.contains("hidden")) { k.toggle("hidden"); this.aufgeklappt++ } } }
    geklappt.set(el, c)
    return c
  }
  const bereichK = klapp(bereich, bereichInhalt, bereichZu)
  const karteK = klapp(karte, inhalt, karteZu)
  const regler = { aufgerufen: 0, alle() { this.aufgerufen++; karte.hidden = false } }
  const controllerFuer = (el, name) =>
    name === "disclosure" ? geklappt.get(el) : (name === "antworten-nachruecken" && el === stapel ? regler : null)
  return { bereich, stapel, karte, kopf, stelle, bereichK, karteK, regler, controllerFuer }
}

test("Antwort im zugeklappten Bereich, im Stapel, selbst zu: alles wird geöffnet", () => {
  const s = seite()
  assert.equal(freilegen(s.karte, s.controllerFuer), true)
  assert.equal(s.karte.hidden, false)
  assert.equal(s.regler.aufgerufen, 1)
  assert.equal(s.karteK.aufgeklappt, 1, "die Antwort selbst klappt auf")
  assert.equal(s.bereichK.aufgeklappt, 1, "der Antworten-Bereich klappt auf")
})

test("Stelle im Text einer zugeklappten Antwort: die Antwort klappt auf", () => {
  const s = seite({ bereichZu: false, versteckt: false })
  assert.equal(freilegen(s.stelle, s.controllerFuer), true)
  assert.equal(s.karteK.aufgeklappt, 1)
  assert.equal(s.regler.aufgerufen, 0)
})

test("Ziel im Kopf einer zugeklappten Antwort: die Antwort bleibt zu", () => {
  const s = seite({ bereichZu: false, versteckt: false })
  assert.equal(freilegen(s.kopf, s.controllerFuer), false)
  assert.equal(s.karteK.aufgeklappt, 0)
})

test("alles schon offen: nichts zu tun", () => {
  const s = seite({ bereichZu: false, versteckt: false, karteZu: false })
  assert.equal(freilegen(s.karte, s.controllerFuer), false)
})
