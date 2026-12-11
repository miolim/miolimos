class Actor < ApplicationRecord
  # #2295: Weckruf quittieren — löscht das Flag nur, wenn es noch den Wert hat,
  # den der Heartbeat gelesen hat. Ein zwischenzeitlich neu gesetztes Flag
  # bleibt stehen und wird beim nächsten Heartbeat gemeldet.
  def weckruf_quittieren!(gelesen)
    Actor.where(id: id, inbox_run_requested_at: gelesen).update_all(inbox_run_requested_at: nil)
    reload
  end

  include ActorPreferences

  # #768 (Hans): explizite Selbst-Identität ("Das bin ich") — die Person-KI,
  # die diesen Actor als Mensch abbildet. Quelle der eigenen E-Mail-Adressen
  # für den Mail-Sync-Filter (ersetzt die Postfach-Überschneidungs-Heuristik).
  belongs_to :person_ki, class_name: "KnowledgeItem", foreign_key: :person_ki_uuid,
             primary_key: :uuid, optional: true

  # Alle E-Mail-Adressen der verknüpften Selbst-KI (lowercase), [] ohne Link.
  def self_email_addresses
    return [] unless person_ki
    person_ki.contact_points.where(kind: "email")
             .pluck(:value).map { |v| v.to_s.strip.downcase }.reject(&:blank?)
  end

  has_many :team_memberships, dependent: :destroy
  has_many :teams, through: :team_memberships

  # #602 S1: System-Rolle. admin = sieht alles (heutiges Verhalten),
  # member = sieht Mitglieds-Topics + intern Öffentliches + Eigenes,
  # guest = reserviert für S3 (wird bis dahin wie member behandelt).
  enum :role, { admin: 0, member: 1, guest: 2 }, default: :member

  has_many :topic_memberships, dependent: :destroy
  has_many :member_topics, through: :topic_memberships, source: :topic

  # Wer ist von der Sichtbarkeits-Filterung ausgenommen? Admins — und
  # Agenten: die arbeiten themenübergreifend und sind übers Capability-
  # System (WAS) gegated; ihre Topic-Einschränkung ist eine S3-Frage.
  #
  # #2061 (Hans): „Ich würde trotzdem norm_builder und norm_tester nicht
  # gegenseitig die Aufgaben anschauen lassen." Seit #2061 ist die Ausnahme
  # JE AGENT abschaltbar. Gesetzt, fällt der Agent unter dieselbe Regel wie
  # ein menschliches Mitglied: eigene Objekte plus das, was an sichtbaren
  # Themen hängt — und damit braucht er eine Mitgliedschaft in SEINEM Thema,
  # sonst sieht er von dort nur, was ihm persönlich zugewiesen ist.
  #
  # Der Schalter gilt nur für Agenten. Ein Admin bleibt ausgenommen: Ihn zu
  # beschränken hieße, den Menschen auszusperren, der die Beschränkung
  # wieder lösen müsste.
  def visibility_exempt?
    return false if is_a?(AgentActor) && visibility_restricted?

    admin? || is_a?(AgentActor)
  end

  # #2872 (cca_builder, Hans in #2868): Wer in IRGENDEINEM Thema schreiben
  # darf, liest Personen/Organisationen themenübergreifend — Linie aus #2755
  # (gemeinsame Stammdaten; wer schreibt, darf jede vorhandene ins Thema
  # holen). Mitgliedschaft auf einem Ober-Thema reicht (vererbt abwärts).
  def schreibt_in_einem_thema?
    return true if visibility_exempt?
    return false if guest?
    Topic.where(creator_id: id).exists? ||
      TopicMembership.where(actor_id: id, role: [:editor, :owner]).exists?
  end

  has_many :capabilities, dependent: :destroy

  has_many :created_topics, class_name: "Topic", foreign_key: :creator_id, dependent: :nullify
  has_many :created_tasks, class_name: "Task", foreign_key: :creator_id, dependent: :nullify
  has_many :assigned_tasks, class_name: "Task", foreign_key: :assignee_id, dependent: :nullify

  has_many :awaitings, foreign_key: :creator_id, dependent: :destroy

  has_many :audit_logs, dependent: :nullify

  # #1675: Hat dieser Akteur Inhalte angelegt, die an ihm hängen? Dann wird er
  # deaktiviert statt gelöscht (Settings::UsersController#destroy).
  def hinterlaesst_inhalte?
    created_topics.exists? || created_tasks.exists? || awaitings.exists? ||
      KnowledgeItem.unscoped.where(creator_id: id).exists?
  end

  # #995: Portokassen-/API-Zugang für die Internetmarke (Einstellungen).
  has_one :internetmarke_credential, dependent: :destroy

  validates :name, presence: true
  validates :type, presence: true

  scope :active, -> { where(active: true) }

  # #384 Phase 2 (Hans, 2026-05-27): Actor-Slug fuer @-Mention-Adressierung.
  # Derived aus name (`Hans Groth` -> `hans-groth`). Eindeutig genug
  # solange Namen sich nicht doppeln (das ist System-Setup-Verantwortung).
  def slug
    name.to_s.parameterize.presence
  end

  # #1052: API-Tokens liegen nur als SHA256-Digest in der DB (wie GitHub-
  # PATs) — hier der eine Hash-Weg für Speichern UND Auth-Lookup.
  def self.digest_api_token(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  # Finder fuer @-Mentions: probiert Name, dann Email-Local-Part, dann Slug.
  # #1058-Nachfund (immoos_builder, 2026-07-18): `-`, `_` und Leerzeichen
  # gelten beim Vergleich als aequivalent — `@immoos-builder` (Mention-Syntax
  # erlaubt kein Leerzeichen, Autoren tippen Bindestrich) muss den Actor
  # `immoos_builder` finden. Actor-Tabelle ist klein (<100), Linear-Scan ok.
  def self.find_by_mention_slug(slug)
    s = slug.to_s.strip.downcase
    return nil if s.empty?
    norm   = ->(v) { v.to_s.downcase.tr("-_", "  ") }
    target = norm.call(s)
    Actor.active.find { |a| norm.call(a.name) == target } ||
      Actor.active.find { |a| norm.call(a.email.to_s.split("@").first) == target } ||
      Actor.active.find { |a| norm.call(a.slug) == target }
  end
end
