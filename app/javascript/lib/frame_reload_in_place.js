// #2282 (Hans): „Wenn ich ein Highlight mache, scheint die Karte neu zu laden
// und alles verschiebt sich, insbesondere sehe ich das gerade gemachte
// Highlight nicht mehr."
//
// Ursache: Jede Änderung an einer Antwort (auch eine Markierung) sendet einen
// Live-Broadcast, der die Antwortliste durch einen LEEREN Frame mit `src`
// ersetzt (shared/_replies_lazy_frame, #232) — jede Sitzung lädt die Liste
// dann mit ihrem eigenen Betrachter nach. In der Zwischenzeit ist die Liste
// leer, der Scroll-Container schrumpft, der Browser kappt `scrollTop` (bis
// auf 0), und stack_card_scroll_preserve merkt sich beim Nachladen nur noch
// den gekappten Wert. Dasselbe trifft jede live eintreffende Antwort, während
// man weiter oben liest.
//
// Abhilfe: Steht der Ziel-Frame schon mit Inhalt im Dokument, ersetzen wir
// ihn nicht, sondern laden ihn AN ORT UND STELLE nach (src setzen bzw.
// reload). Der alte Inhalt bleibt stehen, bis der neue da ist — keine leere
// Phase, und die bestehende Scroll-Erhaltung greift wieder. Gilt nur für
// genau diese Form: replace durch einen inhaltsleeren <turbo-frame src>.
// Alles andere rendert Turbo wie gewohnt.

export function nachladeZiel(stream) {
  if (stream?.getAttribute?.("action") !== "replace") return null
  const vorlage = stream.templateContent || stream.querySelector("template")?.content
  const frame = vorlage?.firstElementChild
  if (!frame || frame.tagName !== "TURBO-FRAME") return null
  const src = frame.getAttribute("src")
  if (!src || frame.childElementCount > 0) return null
  return { id: frame.id, src }
}

function scrollBehaelter(el) {
  let s = el.parentElement
  while (s && s !== document.body) {
    if (/(auto|scroll)/.test(getComputedStyle(s).overflowY) && s.scrollHeight > s.clientHeight) return s
    s = s.parentElement
  }
  return null
}

// Lesestelle merken: die erste sichtbare Antwortkarte, deren Unterkante unter
// der Oberkante des Scroll-Behälters liegt, samt ihrem Abstand dazu. Nach dem
// Nachladen wird um die Differenz korrigiert — so bleibt die Stelle stehen,
// auch wenn sich DARÜBER etwas in der Höhe ändert (z. B. rückt beim Eintreffen
// einer neuen Antwort eine ältere in den eingeklappten Stapel, #2153).
function lesestelle(frame) {
  const behaelter = scrollBehaelter(frame)
  if (!behaelter) return null
  const oben = behaelter.getBoundingClientRect().top
  const karte = [...frame.querySelectorAll("[id^='reply_']")]
    .find(k => !k.closest("[hidden]") && k.getBoundingClientRect().bottom > oben)
  if (!karte) return null
  return { behaelter, id: karte.id, abstand: karte.getBoundingClientRect().top - oben }
}

function zurLesestelle(stelle) {
  if (!stelle || !stelle.behaelter.isConnected) return
  const karte = document.getElementById(stelle.id)
  if (!karte) return
  const jetzt = karte.getBoundingClientRect().top - stelle.behaelter.getBoundingClientRect().top
  stelle.behaelter.scrollTop += jetzt - stelle.abstand
}

export function anOrtNachladen(frame, src) {
  const stelle = lesestelle(frame)
  // Nach dem Einsetzen: zwei Frames warten, damit vorher die Klapp-Zustände
  // (disclosure, antworten-nachruecken) und stack_card_scroll_preserve ihre
  // Arbeit getan haben — wir korrigieren nur noch den Rest.
  frame.addEventListener("turbo:frame-load", () => {
    requestAnimationFrame(() => requestAnimationFrame(() => zurLesestelle(stelle)))
  }, { once: true })
  if (frame.getAttribute("src") === src) {
    frame.reload()
  } else {
    frame.setAttribute("src", src)
  }
}

document.addEventListener("turbo:before-stream-render", (event) => {
  const ziel = nachladeZiel(event.target)
  if (!ziel) return
  const frames = [...event.target.targetElements].filter(el => el.tagName === "TURBO-FRAME" && el.id === ziel.id)
  // Nur übernehmen, wenn ALLE Ziele bestehende Frames sind; sonst macht
  // Turbo es wie bisher (z. B. Ziel gerade nicht im Dokument).
  if (frames.length === 0 || frames.length !== event.target.targetElements.length) return
  const original = event.detail.render
  event.detail.render = (stream) => {
    try {
      frames.forEach(frame => anOrtNachladen(frame, ziel.src))
    } catch (e) {
      console.warn("frame_reload_in_place:", e)
      return original(stream)
    }
  }
})
