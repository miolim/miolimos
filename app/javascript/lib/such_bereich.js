// #2491 (Hans): Bereich der Suche im Suchschlitz — alles, das aktuelle
// Projekt oder nur die offenen Cards. Hier steht, was sich OHNE Browser
// rechnen und testen lässt: was der Stack hergibt, der Bereichstext und der
// Payload. Die Form des Bereichstexts und des Payloads muss zeichengleich zu
// SearchQuery (Ruby) sein — dort steht die Beschreibung.

// Aus den Stack-Kennungen der offenen Cards (in Reihenfolge):
//   projekt  Slug, wenn die ERSTE Card eine Projekt-Card ist — die Card
//            selbst (`topic:<slug>`) oder eine Projekt-Liste
//            (`list:topic:<slug>` bzw. `list:topic:<slug>:<reiter>`)
//   karten   die Einzel-Cards; Listen zählen nicht, und die Ergebnis-Cards
//            der Suche ohnehin nicht
export function stackLage(kennungen) {
  const ids = (kennungen || []).filter(Boolean)
  const erste = ids[0] || ""
  let projekt = ""
  if (erste.startsWith("topic:")) projekt = erste.slice("topic:".length)
  else if (erste.startsWith("list:topic:")) projekt = erste.slice("list:topic:".length).split(":")[0]
  const karten = ids.filter((id) => !id.startsWith("list:") && !id.includes(","))
  return { projekt, karten }
}

// Der Bereich, der wirklich gilt: Ein gewählter Bereich, den der Stack nicht
// (mehr) hergibt, fällt auf „alles“ zurück.
export function gueltigerBereich(gewaehlt, lage) {
  if (gewaehlt === "projekt" && lage.projekt) return "projekt"
  if (gewaehlt === "stack" && lage.karten.length) return "stack"
  return "alles"
}

// "p:<slug>" / "s:<id>,<id>" / "" — wie SearchQuery.bereich_text.
export function bereichText(bereich, lage) {
  if (bereich === "projekt" && lage.projekt) return `p:${lage.projekt}`
  if (bereich === "stack" && lage.karten.length) return `s:${lage.karten.join(",")}`
  return ""
}

// base64url ohne Padding über die UTF-8-Bytes (btoa kann nur Latin-1).
export function b64url(text) {
  const bytes = new TextEncoder().encode(text)
  let binary = ""
  bytes.forEach((b) => { binary += String.fromCharCode(b) })
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}

// Payload der Ergebnis-Card — wie SearchQuery.encode_payload.
export function suchPayload(begriff, bereichstext = "") {
  return bereichstext ? `${b64url(begriff)}.${b64url(bereichstext)}` : b64url(begriff)
}

// Reihum zum nächsten (oder vorigen) der angebotenen Bereiche.
export function naechsterBereich(angebot, aktuell, rueckwaerts = false) {
  if (!angebot.length) return aktuell
  const i = Math.max(0, angebot.indexOf(aktuell))
  return angebot[(i + (rueckwaerts ? angebot.length - 1 : 1)) % angebot.length]
}
