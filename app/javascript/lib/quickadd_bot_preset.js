// #2085 (Hans): „ein zusätzliches Icon ganz links, das nur angezeigt wird und
// dann auch vorausgewählt ist, wenn ein Topic mit Agentenvorauswahl im Stack
// angezeigt wird. Die Auswahl von Topic und Agent wäre dann entsprechend."
//
// Hier steht nur die ENTSCHEIDUNG, welches Thema den Bot-Knopf bestimmt — als
// reine Funktion, ohne DOM und ohne Import. Zwei Gründe: Sie ist damit ohne
// Browser prüfbar (`node --test`), und die Regel steht an einer Stelle statt
// im Controller verstreut.
//
// Die Regel (Hans' Antwort auf meine Rückfrage): **das am weitesten rechts
// liegende Thema mit Agent.** Er schaltet Themen meist über die Seitenleiste
// um und hat dann nur eines offen — das ist der Unterfall davon.

// Aus einer Card-Kennung das Themen-Kürzel lesen, oder null.
// Kennungen sind `topic:<slug>` und `list:topic:<slug>[:<reiter>]` (#350).
// Ein Kürzel enthält keinen Doppelpunkt (es entsteht aus `parameterize`),
// darum ist das Zerlegen daran eindeutig.
export function themaKennung(kennung) {
  if (!kennung) return null
  const teile = String(kennung).split(":")
  if (teile[0] === "topic" && teile[1]) return teile[1]
  if (teile[0] === "list" && teile[1] === "topic" && teile[2]) return teile[2]
  return null
}

// `kennungen` in Dokumentreihenfolge (links nach rechts), `hatAgent(slug)`
// sagt, ob an diesem Thema ein nutzbarer Agent hängt. Rückgabe: das Kürzel
// des maßgeblichen Themas oder null.
//
// Von rechts nach links gesucht: Die rechte Card ist die, auf die man schaut.
export function themaFuerBot(kennungen = [], hatAgent = () => false) {
  for (let i = kennungen.length - 1; i >= 0; i--) {
    const slug = themaKennung(kennungen[i])
    if (slug && hatAgent(slug)) return slug
  }
  return null
}
