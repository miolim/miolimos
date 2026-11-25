// #2493: Cards am Rücken ziehen — die Rechnung ohne Browser.
import { test } from "node:test"
import assert from "node:assert/strict"
import { istZiehen, reiheLinks, zielIndex, reihenfolge, einfuegenVor, bewegt, ZIEH_SCHWELLE }
  from "../../app/javascript/lib/stack_ziehen.js"

test("unter der Schwelle ist es ein Klick", () => {
  assert.equal(istZiehen(0, 0), false)
  assert.equal(istZiehen(ZIEH_SCHWELLE - 2, 0), false)
  assert.equal(istZiehen(ZIEH_SCHWELLE, 0), true)
  assert.equal(istZiehen(-5, -5), true)
})

test("die Reihe kommt zum Zeiger: der gezogene Ruecken sitzt mittig darunter", () => {
  // 5 Ruecken zu 28 px, gezogen wird Nr. 2, Zeiger bei 500 → Mitte 2*28+14=70
  assert.equal(reiheLinks(500, 2, 28, 5, 0, 1400), 430)
  assert.equal(zielIndex(500, 430, 28, 5), 2)
})

test("die Reihe ragt nie aus dem Bild", () => {
  assert.equal(reiheLinks(5, 3, 28, 5, 240, 1400), 240)            // links geklemmt
  assert.equal(reiheLinks(1395, 0, 28, 5, 240, 1400), 1400 - 140)  // rechts geklemmt
  assert.equal(reiheLinks(300, 0, 28, 100, 240, 1400), 240)        // breiter als das Bild
})

test("Zielstelle aus der Zeigerposition, an den Enden geklemmt", () => {
  assert.equal(zielIndex(430, 430, 28, 5), 0)
  assert.equal(zielIndex(457, 430, 28, 5), 0)
  assert.equal(zielIndex(458, 430, 28, 5), 1)
  assert.equal(zielIndex(100, 430, 28, 5), 0)
  assert.equal(zielIndex(9999, 430, 28, 5), 4)
})

test("Reihenfolge beim Wandern", () => {
  assert.deepEqual(reihenfolge(4, 0, 2), [1, 2, 0, 3])
  assert.deepEqual(reihenfolge(4, 3, 0), [3, 0, 1, 2])
  assert.deepEqual(reihenfolge(4, 1, 1), [0, 1, 2, 3])
  assert.deepEqual(reihenfolge(4, 2, 99), [0, 1, 3, 2])
  assert.deepEqual(reihenfolge(3, 7, 0), [0, 1, 2])
})

test("Einfuegen: vor welcher urspruenglichen Stelle, null = ans Ende", () => {
  assert.equal(einfuegenVor(4, 0, 2), 3)     // [1,2,0,3] → vor 3
  assert.equal(einfuegenVor(4, 0, 3), null)  // ans Ende
  assert.equal(einfuegenVor(4, 3, 0), 0)     // ganz nach vorn
  assert.equal(einfuegenVor(4, 2, 1), 1)
  assert.equal(bewegt(1, 1), false)
  assert.equal(bewegt(1, 2), true)
})
