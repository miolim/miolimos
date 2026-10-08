// #1851 R6 (Hans): „sollte die rechte Card bis auf den Spine zusammenklappen
// und die linke Card entsprechend den ganzen linken Bereich einnehmen."
//
// Die Anker-Regeln von scrollCardIntoView (Hans' Spezifikation aus #224 6f-3)
// standen bis hierher inline und waren nie geprüft. Jetzt sind sie eine reine
// Funktion — und die neue Stufen-Variante steht daneben.
import { test } from "node:test"
import assert from "node:assert/strict"
import { scrollZiel } from "../../app/javascript/lib/blade_stack_scroll.js"

// Ein Fenster, in dem die Card zwischen 0 und 1202 frei stehen darf.
const rahmen = { minScroll: 0, maxScroll: 1202 }

test("next: ist die Card ganz zu sehen, bleibt der Stapel stehen", () => {
  assert.equal(scrollZiel({ direction: "next", current: 400, ...rahmen }), 400)
})

test("next: sonst rechtsbuendig", () => {
  assert.equal(scrollZiel({ direction: "next", current: 1500, ...rahmen }), 0)
  assert.equal(scrollZiel({ direction: "next", current: -50, ...rahmen }), 0)
})

test("prev: ist die Card ganz zu sehen, bleibt der Stapel stehen", () => {
  assert.equal(scrollZiel({ direction: "prev", current: 400, ...rahmen }), 400)
})

test("prev: sonst linksbuendig", () => {
  assert.equal(scrollZiel({ direction: "prev", current: 1500, ...rahmen }), 1202)
})

test("ohne Richtung wird nur zurueckgeholt, was aus dem Rahmen faellt", () => {
  assert.equal(scrollZiel({ direction: undefined, current: 400, ...rahmen }), 400)
  assert.equal(scrollZiel({ direction: undefined, current: 1500, ...rahmen }), 1202)
  assert.equal(scrollZiel({ direction: undefined, current: -20, minScroll: 10, maxScroll: 1202 }), 10)
})

// Hans' Fall, nachgerechnet: Fenster 1994, Themenliste auf 1230 (Stufe
// „Fokus auf der ersten Wissens-Card"), diese Card 736 breit, rechts eine
// weitere als Rücken. cardX = 1230, cardW = 736, rightPile = 28.
//   minScroll = 1230 + 736 - 1994 + 28 = 0
//   maxScroll = 1230 - 1*28            = 1202
// Der Stapel stand auf 150,4 — nach den alten Regeln „schon sichtbar", und
// genau deshalb überlappte die fokussierte Card die breite links von ihr.
test("stufe: faehrt die Soll-Position an, auch wenn die Card schon sichtbar ist", () => {
  assert.equal(scrollZiel({ direction: "stufe", current: 150.4, ...rahmen }), 0)
})

test("stufe: und bleibt dort, wenn der Stapel schon richtig steht", () => {
  assert.equal(scrollZiel({ direction: "stufe", current: 0, ...rahmen }), 0)
})

// Die Stufe, in der der Platz nicht mehr reicht: Fokus auf der äußersten
// rechten Card, Themenliste auf ihrer Standardbreite 672.
//   cardX = 672 + 736 = 1408, cardW = 736, rightPile = 0
//   minScroll = 1408 + 736 - 1994 = 150
test("stufe: reicht der Platz nicht, ist die Soll-Position eben nicht null", () => {
  assert.equal(scrollZiel({ direction: "stufe", current: 0, minScroll: 150, maxScroll: 1352 }), 150)
})
