// #1695 (Hans): „Zum Dashboard hinzufügen" kam nicht an. #1005 schrieb die
// Card nur in die Browser-Keys (sessionStorage/localStorage), aus denen das
// Dashboard damals beim Öffnen seinen Stack holte. Seit #1066 rendert der
// Server den zuletzt offenen Dashboard-Stack aus dem DB-Snapshot — die
// Browser-Keys liest niemand mehr. Also gehört die Card in den Snapshot.
//
// Reine Logik ohne DOM und ohne Netz; das Holen/Schreiben macht der Aufrufer
// über StackSnapshotSync.

// Der History-Bucket, aus dem DashboardController#restored_stack_tokens
// zuerst liest (LIST_HISTORY_KEY).
export const DASHBOARD_HISTORY_KEY = "stack.history.list:dashboard"
export const DASHBOARD_DEFAULT_TOKEN = "list:dashboard"

// Die Karten-Folge des jüngsten Snapshots — dieselbe Wahl wie
// StackSnapshot.latest_trail_tokens (saved_at absteigend, gepinnt oder nicht).
export function juengsteTokens(entries) {
  const sortiert = [...(entries || [])].sort((a, b) => String(b.savedAt || "").localeCompare(String(a.savedAt || "")))
  for (const e of sortiert) {
    const letzte = Array.isArray(e.trail) ? e.trail[e.trail.length - 1] : null
    const tokens = (Array.isArray(letzte) ? letzte : []).map((t) => String(t).trim()).filter(Boolean)
    if (tokens.length) return tokens
  }
  return null
}

// Der Snapshot, der nach dem Anhängen geschrieben werden soll — oder null,
// wenn die Card schon im Dashboard-Stack steht (dann gibt es nichts zu tun).
export function dashboardAnhangSnapshot(entries, uuid) {
  if (!uuid) return null
  const basis = juengsteTokens(entries) || [DASHBOARD_DEFAULT_TOKEN]
  if (basis.includes(uuid)) return null
  const tokens = [...basis, uuid]
  return { trail: [tokens], current: 0 }
}
