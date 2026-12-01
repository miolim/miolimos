// #2625 (Hans): Das Browsertab-Icon zeigt, womit der Stack beginnt.
//   Topic als Stack-Start  → Quadrat in der Topic-Farbe mit Anfangsbuchstaben
//   andere Liste oder Card → deren Icon (Aufgaben: Kästchen mit Häkchen)
//   unbekannt              → das normale App-Icon
// Bewusst importfrei (node --test).

// Reihenfolge zählt: längere Präfixe vor kürzeren (list:topic: vor list:).
const REGELN = [
  ["list:topic:", "topic"], ["topic:", "topic"], ["topicprops:", "topic"],
  ["render:topic:", "topic"], ["refs:topic:", "topic"],
  ["list:tasks", "tasks"], ["task:", "tasks"], ["antwort:", "tasks"], ["faeden:task-", "tasks"],
  ["list:dashboard", "gauge"], ["list:pinned", "pin"], ["list:history", "history"],
  ["list:topics", "folder"],
  ["list:inbox_items", "inbox"], ["inboxitem:", "inbox"],
  ["list:awaitings", "waiting"], ["awaiting:", "waiting"],
  ["list:communications", "communications"], ["communication:", "communications"],
  ["list:knowledge_items", "knowledge"], ["refs:ki:", "knowledge"], ["faeden:", "knowledge"],
  ["list:persons", "users"],
  ["list:time_entries", "timer"], ["time:", "timer"],
  ["list:calendar", "calendar"],
  ["list:documents", "file_text"], ["document:", "file_text"], ["pdfcard:", "file_text"],
  ["list:invoices", "banknote"], ["invoice:", "banknote"], ["invoiceline:", "banknote"],
  ["list:bank_ledgers", "banknote"], ["bankledger:", "banknote"],
  ["list:sources", "quote"], ["src:", "quote"],
  ["list:tags", "tag"], ["list:tag:", "tag"],
  ["list:search:", "search"],
  ["list:settings", "gear"], ["settings:", "gear"], ["settingssub:", "gear"],
  ["help:", "manual"]
]

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

// Name des Icons für die Card mit dieser Stack-Kennung — "topic" heißt
// Topic-Quadrat, null heißt App-Icon.
export function iconFuer(uuid) {
  const id = String(uuid || "")
  for (const [praefix, name] of REGELN) {
    if (praefix.endsWith(":") || praefix.endsWith("-") ? id.startsWith(praefix) : (id === praefix || id.startsWith(praefix + ":"))) {
      return name
    }
  }
  return UUID.test(id) ? "knowledge" : null   // nackte uuid = Wissenseintrag
}

// Weiß oder fast schwarz auf der Topic-Farbe, je nach Helligkeit.
export function schriftFarbe(hex) {
  const m = /^#?([0-9a-f]{6})$/i.exec(String(hex || "").trim())
  if (!m) return "#ffffff"
  const n = parseInt(m[1], 16)
  const r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255
  return (0.299 * r + 0.587 * g + 0.114 * b) > 160 ? "#0f172a" : "#ffffff"
}

function esc(s) {
  return String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;" }[c]))
}

// SVG für das Topic-Quadrat.
export function topicSvg(name, farbe) {
  const bg = /^#[0-9a-f]{6}$/i.test(String(farbe || "")) ? farbe : "#94a3b8"
  const buchstabe = (Array.from(String(name || "").trim())[0] || "?").toUpperCase()
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">` +
    `<rect width="32" height="32" rx="7" fill="${bg}"/>` +
    `<text x="16" y="23" text-anchor="middle" font-family="system-ui,Arial,sans-serif" font-size="20" ` +
    `font-weight="700" fill="${schriftFarbe(bg)}">${esc(buchstabe)}</text></svg>`
}

// SVG für ein Linien-Icon (Inhalt eines 24er-Icons) auf heller Kachel —
// lesbar auf hellen wie dunklen Tab-Leisten.
export function iconSvg(innen) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">` +
    `<rect width="32" height="32" rx="7" fill="#ffffff" stroke="#cbd5e1"/>` +
    `<g transform="translate(4 4)" fill="none" stroke="#334155" stroke-width="2" ` +
    `stroke-linecap="round" stroke-linejoin="round">${innen}</g></svg>`
}

export function alsDatenUrl(svg) {
  return "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg)
}
