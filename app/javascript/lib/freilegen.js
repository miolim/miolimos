// #2321 R1 (Hans): „:ui:nebenfaden_zur_antwort: funktioniert noch nicht, wenn
// alle Antworten in der Zielaufgabe eingeklappt sind. Die entsprechende
// Antwort müsste ggf. eingeblendet und geöffnet werden."
//
// Ein Sprungziel kann dreifach verdeckt sein:
//   1. der ganze Antworten-Bereich ist zugeklappt (disclosure am <section>),
//   2. die Antwort liegt im Stapel älterer Antworten (hidden, #2153),
//   3. die Antwort selbst ist zugeklappt (disclosure an der Karte) — oder
//      die Stelle liegt im Text einer zugeklappten Antwort.
// Vorher kannte nur die Gliederung (#2278 Stufe 3) die Fälle 2 und 3, und
// jeder Sprung hätte die Regel neu nachbauen müssen. Jetzt steht sie EINMAL
// hier: vom Ziel aus alle Vorfahren hinauf und jeden Verdecker öffnen.
//
// `controllerFuer(element, name)` ist application.getControllerForElement…
// — als Parameter, damit die Regel ohne Stimulus testbar bleibt (node-Test).
// Liefert true, wenn etwas geöffnet wurde (dann erst nach dem nächsten
// Frame scrollen, sonst misst scrollIntoView das alte Layout).
export function freilegen(ziel, controllerFuer) {
  let geoeffnet = false
  for (let el = ziel; el && el.nodeType === 1; el = el.parentElement) {
    if (el.hidden && el.matches?.("[id^='reply_']")) {
      const stapel = el.parentElement?.closest?.("[data-controller~='antworten-nachruecken']")
      const regler = stapel && controllerFuer(stapel, "antworten-nachruecken")
      if (regler) { regler.alle(); geoeffnet = true }
    }
    if (el.matches?.("[data-controller~='disclosure']")) {
      const klapp = controllerFuer(el, "disclosure")
      // Nur aufklappen, was das Ziel verdeckt: Liegt das Ziel im Kopf der
      // Komponente (nicht im Inhalt), bleibt sie, wie sie ist — außer das
      // Ziel IST die Komponente (die Antwort-Karte selbst).
      const verdeckt = klapp?.hasContentTarget &&
        klapp.contentTarget.classList.contains("hidden") &&
        (el === ziel || klapp.contentTarget.contains(ziel))
      if (verdeckt) { klapp.expand(); geoeffnet = true }
    }
  }
  return geoeffnet
}

// Freilegen, dann hinscrollen und aufleuchten lassen.
export function freilegenUndZeigen(ziel, controllerFuer, { block = "center", klasse = "section-flash" } = {}) {
  freilegen(ziel, controllerFuer)
  requestAnimationFrame(() => {
    ziel.scrollIntoView({ block, behavior: "smooth" })
    ziel.classList.remove(klasse)
    void ziel.offsetWidth
    ziel.classList.add(klasse)
  })
}
