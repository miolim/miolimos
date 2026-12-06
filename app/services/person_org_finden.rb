# #2755 (cca_builder): Vor dem Anlegen einer Personen- oder Organisations-KI
# prüfen, ob es sie schon gibt — auch außerhalb der Themen des Agenten.
#
# Gemessen am 06.12.2026: 557 von 565 Personen/Organisationen hängen an
# keinem Thema (Autoren-Stubs aus Quellen-Importen, Researcher-Notizen,
# Hans' Kontakte). Ein Agent mit eingeschränkter Sicht sieht sie nicht und
# legte bisher Dubletten an. Sie einfach sichtbar zu machen, ginge aber zu
# weit: 46 davon tragen Kontaktdaten (Adresse, Telefon, Bankverbindung).
#
# Regel (eine Stelle, `uebernehmbar?`):
#   - sichtbar               → gefunden; ist sie beschreibbar, kommt das
#                              Thema dazu
#   - unsichtbar, themenlos, ohne Kontaktdaten und ohne Beziehungen zu
#     Personen               → übernommen: das Thema des Agenten kommt dazu
#   - unsichtbar, sonst      → Fehler „existiert, nicht übernehmbar“ ohne
#                              Inhalt; die Entscheidung trifft ein Mensch
#   - nichts gefunden        → neu angelegt
#
# Treffer = gleicher item_type und Titel ODER Alias gleich (ohne Groß-/
# Kleinschreibung), nicht gelöscht.
class PersonOrgFinden
  ARTEN = %w[person organization].freeze

  Ergebnis = Struct.new(:status, :item, :fehler, :anzahl, keyword_init: true)

  class Ungueltig < StandardError; end

  def initialize(actor:, title:, item_type:, topic:, aliases: [], content: nil)
    @actor     = actor
    @title     = title.to_s.strip
    @item_type = item_type.to_s
    @topic     = topic
    @aliases   = Array(aliases).map { |a| a.to_s.strip }.reject(&:empty?)
    @content   = content
  end

  def call
    raise Ungueltig, "item_type must be one of: #{ARTEN.join(', ')}" unless ARTEN.include?(@item_type)
    raise Ungueltig, "title required" if @title.empty?
    raise Ungueltig, "topic not found" unless @topic
    raise Ungueltig, "topic #{@topic.slug} is not writable for #{@actor.name}" unless @topic.writable_by?(@actor)

    treffer = self.class.treffer(@title, @item_type).to_a
    return Ergebnis.new(status: :mehrdeutig, anzahl: treffer.size) if treffer.size > 1
    return anlegen if treffer.empty?

    item = treffer.first
    if item.visible_to?(@actor)
      thema_dazu(item) if item.writable_by?(@actor)
      Ergebnis.new(status: :gefunden, item: item)
    elsif self.class.uebernehmbar?(item)
      thema_dazu(item)
      Ergebnis.new(status: :uebernommen, item: item)
    else
      Ergebnis.new(status: :nicht_uebernehmbar)
    end
  end

  def self.treffer(title, item_type)
    t = title.to_s.strip.downcase
    KnowledgeItem.where(deleted_at: nil, item_type: item_type)
                 .where("lower(title) = :t OR EXISTS (SELECT 1 FROM unnest(aliases) AS a WHERE lower(a) = :t)", t: t)
  end

  # Darf ein Agent eine Person/Organisation, die er nicht sieht, in sein
  # Thema holen? Nur, wenn dadurch nichts Privates sichtbar wird.
  def self.uebernehmbar?(item)
    KnowledgeItemTopic.where(knowledge_item_uuid: item.uuid).none? &&
      item.postal_addresses.none? && item.contact_points.none? && item.bank_accounts.none? &&
      Relationship.where("from_uuid = :u OR to_uuid = :u", u: item.uuid).none?
  end

  private

  def anlegen
    item = FileProxy.create(actor: @actor, title: @title, item_type: @item_type,
                            content: @content.to_s, topics: [@topic.slug])
    FileProxy.update(actor: @actor, knowledge_item: item, aliases: @aliases) if @aliases.any?
    Ergebnis.new(status: :angelegt, item: item)
  end

  # Erst die Zuordnung (danach ist die KI für den Agenten beschreibbar),
  # dann über FileProxy re-exportieren, damit Datei und Historie stimmen.
  def thema_dazu(item)
    vorhanden = item.topics.pluck(:slug)
    return if vorhanden.include?(@topic.slug)
    KnowledgeItemTopic.find_or_create_by!(knowledge_item_uuid: item.uuid, topic_id: @topic.id)
    FileProxy.update(actor: @actor, knowledge_item: item.reload, topics: vorhanden + [@topic.slug])
  end
end
