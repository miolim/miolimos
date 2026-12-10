# #816: Geräteübergreifender Stack-Verlauf. Ein Snapshot = eine Stack-
# Komposition (Trail + Position) je Nutzer und History-Bucket
# (history_key, z. B. "knowledge.stack.history"). Dedup über die finale
# Card-Folge — identisch zur bisherigen localStorage-Semantik
# (lib/blade_stack_history.js); der Client cached weiterhin lokal.
class StackSnapshot < ApplicationRecord
  MAX_RECENT = 10  # wie NOTE_STACK_HISTORY_MAX clientseitig

  belongs_to :actor

  validates :history_key, :dedup_key, :saved_at, presence: true
  validates :trail, presence: true

  scope :for_bucket, ->(actor, key) { where(actor: actor, history_key: key) }

  def self.dedup_key_for(trail)
    Array(trail.last).join(",")
  end

  # #1066: Die Karten-Folge des juengsten Snapshots eines Buckets — die
  # Tokens sind dieselben, die `?stack=` versteht (BladeStackLoader), weil
  # der Client den Trail aus `data-uuid` der offenen Cards baut. Damit kann
  # der Server den zuletzt offenen Stack direkt rendern, statt ihn vom
  # Browser Card fuer Card nachladen zu lassen. nil, wenn nichts brauchbar
  # da ist — der Aufrufer faellt dann auf seinen Default zurueck.
  def self.latest_trail_tokens(actor:, history_key:)
    return nil if actor.nil?
    snap = for_bucket(actor, history_key).order(saved_at: :desc).first
    return nil if snap.nil?
    Array(snap.trail).last.then { |tokens| Array(tokens).map { |t| t.to_s.strip }.reject(&:empty?).presence }
  end

  # Upsert nach Dedup-Key: gleiche End-Komposition = ein Eintrag, der
  # Jüngere gewinnt; pinned bleibt erhalten (ODER-Semantik). Non-pinned
  # werden je Bucket auf MAX_RECENT getrimmt.
  def self.record!(actor:, history_key:, trail:, current:, pinned: nil, pfad: nil)
    dk = dedup_key_for(trail)
    raise ArgumentError, "leerer Trail" if dk.blank?
    snap = find_or_initialize_by(actor: actor, history_key: history_key, dedup_key: dk)
    snap.trail    = trail
    snap.current  = current.to_i.clamp(0, [trail.size - 1, 0].max)
    snap.pinned   = pinned.nil? ? (snap.pinned || false) : pinned
    # #2368: die Seite, auf der der Stack lag. Ein Pin-Umschalten aus dem
    # Drawer schickt keine mit und darf die gemerkte nicht löschen.
    snap.pfad     = pfad if pfad.present?
    snap.saved_at = Time.current
    snap.save!
    trim!(actor, history_key)
    snap
  end

  def self.trim!(actor, history_key)
    keep = for_bucket(actor, history_key).where(pinned: false)
             .order(saved_at: :desc).limit(MAX_RECENT).ids
    for_bucket(actor, history_key).where(pinned: false).where.not(id: keep).delete_all
  end

  # #2368: Die Seite kommt vom Browser — nur ein eigener, relativer Pfad
  # wird übernommen (kein `//host`, keine Abfrage), sonst bliebe sie leer.
  def self.pfad_bereinigt(roh)
    s = roh.to_s.strip
    return nil unless s.match?(%r{\A/(?!/)[A-Za-z0-9_\-/.]*\z}) && s.length <= 200
    s
  end

  # #2368: Ältere Einträge haben keine Seite. Für die Fächer einer Seite ist
  # sie bekannt; ein Stack, der mit einer Liste beginnt, hängt nicht an der
  # Seite (sein Fach ist die Liste), dort genügt das Dashboard.
  PFAD_JE_FACH = {
    "tasks.stack.history"          => "/tasks",
    "knowledge.stack.history"      => "/knowledge_items",
    "dashboard.stack.history"      => "/dashboard",
    "settings.stack.history"       => "/settings",
    "invoices.stack.history"       => "/invoices",
    "communications.stack.history" => "/communications",
    "topics.stack.history"         => "/topics",
    "documents.stack.history"      => "/documents",
    "tags.stack.history"           => "/tags",
    "pinned.stack.history"         => "/pinned"
  }.freeze

  def seite
    return pfad if pfad.present?
    return PFAD_JE_FACH[history_key] if PFAD_JE_FACH.key?(history_key)
    if (m = history_key.to_s.match(/\Atopic\.([^.]+)\.stack\.history\z/)) then return "/topics/#{m[1]}" end
    "/dashboard"
  end

  # Die Cards an der gemerkten Position (wie der Drawer sie wiederherstellt).
  def karten
    t = Array(trail)
    Array(t[current.to_i] || t.last).map { |k| k.to_s.strip }.reject(&:empty?)
  end

  # Spiegel von listenKern (app/javascript/lib/stack_merkplatz.js, #1927):
  # Die Reiter einer Themen-Card sind dieselbe Card.
  # #2847 (aus immoOS #1691): Der Reiter hinter dem Punkt (`<uuid>.communication`,
  # `list:time_entries.task`) gehört ebenfalls nicht zur Card.
  def self.listen_kern(token)
    s = BladeStackLoader.ohne_reiter(token)
    return s unless s.start_with?("list:topic:")
    "list:topic:#{s.delete_prefix('list:topic:').split(':').first}"
  end

  def as_client_json
    { id: id, trail: trail, current: current, pinned: pinned,
      savedAt: saved_at.iso8601, dedupKey: dedup_key }
  end
end
