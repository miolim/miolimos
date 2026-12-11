# #2755 (cca_builder): Vor dem Anlegen einer Personen- oder Organisations-KI
# prüfen, ob es sie schon gibt — auch außerhalb der Themen des Agenten.
#
# Gemessen am 06.12.2026: 557 von 565 Personen/Organisationen hängen an
# keinem Thema (Autoren-Stubs aus Quellen-Importen, Researcher-Notizen,
# Kontakte). Ein Agent mit eingeschränkter Sicht sieht sie nicht und legte
# bisher Dubletten an.
#
# Hans (#2755): „Ich würde hier in miolimOS keine Grenze ziehen; auch andere
# Personen sollen Kontaktdaten bekommen." Personen und Organisationen sind
# gemeinsame Stammdaten: Wer in einem Thema schreiben darf, darf jede
# vorhandene Person/Organisation dorthin holen — auch mit Kontaktdaten,
# auch aus einem fremden Thema. (Eine erste Fassung sperrte themengebundene
# und Einträge mit Kontaktdaten; das hat Hans verworfen.)
#
#   - sichtbar und beschreibbar, oder unsichtbar → das Thema kommt dazu
#     („gefunden“ bzw. „übernommen“)
#   - sichtbar, aber nur lesbar → gefunden, ohne Thema (ein Lese-Thema soll
#     kein Schreibrecht verschaffen)
#   - mehrere Treffer → Rückfrage
#   - nichts gefunden → neu angelegt
#
# Treffer = gleicher item_type und Titel ODER Alias gleich (ohne Groß-/
# Kleinschreibung), nicht gelöscht.
class PersonOrgFinden
  ARTEN = %w[person organization].freeze

  Ergebnis = Struct.new(:status, :item, :fehler, :anzahl, keyword_init: true)

  class Ungueltig < StandardError; end

  def initialize(actor:, title:, item_type:, topic:, aliases: [], content: nil, stammdaten: {})
    @actor     = actor
    @title     = title.to_s.strip
    @item_type = item_type.to_s
    @topic     = topic
    @aliases   = Array(aliases).map { |a| a.to_s.strip }.reject(&:empty?)
    @content   = content
    @stammdaten = stammdaten.to_h   # #2773: nur beim Anlegen; Vorhandenes bleibt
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
    else
      thema_dazu(item)
      Ergebnis.new(status: :uebernommen, item: item)
    end
  end

  def self.treffer(title, item_type)
    t = title.to_s.strip.downcase
    KnowledgeItem.where(deleted_at: nil, item_type: item_type)
                 .where("lower(title) = :t OR EXISTS (SELECT 1 FROM unnest(aliases) AS a WHERE lower(a) = :t)", t: t)
  end

  # #2872: Lesesicht auf KIs — sonst themengebunden, Personen/Organisationen
  # aber für jeden, der irgendwo schreibt (siehe Actor#schreibt_in_einem_thema?).
  def self.lesbar_fuer(actor)
    sichtbar = KnowledgeItem.visible_to(actor)
    return sichtbar unless actor&.schreibt_in_einem_thema?
    KnowledgeItem.where(uuid: sichtbar.select(:uuid)).or(KnowledgeItem.where(item_type: ARTEN))
  end

  # #2872: mögliche Dubletten — dieselbe Regel wie `treffer` (gleiche Art,
  # Titel oder Alias gleich ohne Groß-/Kleinschreibung), über ALLE Einträge.
  # Überlappende Paare werden zu einer Gruppe zusammengezogen (A=B über den
  # Titel, B=C über einen Alias → A, B, C). Rückgabe: Arrays von uuids,
  # älteste zuerst.
  def self.dubletten(item_type)
    raise Ungueltig, "item_type must be one of: #{ARTEN.join(', ')}" unless ARTEN.include?(item_type.to_s)
    sql = KnowledgeItem.sanitize_sql([<<~SQL, KnowledgeItem.item_types.fetch(item_type.to_s)])
      SELECT schluessel, string_agg(DISTINCT ki.uuid, ',') AS uuids
      FROM knowledge_items ki
      CROSS JOIN LATERAL (
        SELECT lower(btrim(ki.title)) AS schluessel
        UNION SELECT lower(btrim(a)) FROM unnest(ki.aliases) AS a
      ) k
      WHERE ki.deleted_at IS NULL AND ki.item_type = ? AND k.schluessel <> ''
      GROUP BY schluessel
      HAVING count(DISTINCT ki.uuid) > 1
    SQL
    paare = KnowledgeItem.connection.select_rows(sql).map { |_, uuids| uuids.split(",") }
    gruppen_zusammenziehen(paare)
  end

  def self.gruppen_zusammenziehen(listen)
    gruppen = []
    listen.each do |liste|
      ueberlappend, rest = gruppen.partition { |g| (g & liste).any? }
      gruppen = rest + [(ueberlappend.flatten + liste).uniq]
    end
    alter = KnowledgeItem.where(uuid: gruppen.flatten).pluck(:uuid, :created_at).to_h
    gruppen.map { |g| g.sort_by { |u| alter[u] } }
  end

  private

  def anlegen
    item = FileProxy.create(actor: @actor, title: @title, item_type: @item_type,
                            content: @content.to_s, topics: [@topic.slug])
    nachtrag = @stammdaten.merge(@aliases.any? ? { aliases: @aliases } : {})
    FileProxy.update(actor: @actor, knowledge_item: item, **nachtrag) if nachtrag.any?
    Ergebnis.new(status: :angelegt, item: item)
  end

  def thema_dazu(item) = self.class.thema_dazu(item, @topic, @actor)


  # Erst die Zuordnung (danach ist die KI für den Agenten beschreibbar),
  # dann über FileProxy re-exportieren, damit Datei und Historie stimmen.
  def self.thema_dazu(item, topic, actor)
    vorhanden = item.topics.pluck(:slug)
    return if vorhanden.include?(topic.slug)
    KnowledgeItemTopic.find_or_create_by!(knowledge_item_uuid: item.uuid, topic_id: topic.id)
    FileProxy.update(actor: actor, knowledge_item: item.reload, topics: vorhanden + [topic.slug])
  end

  # #2872: Vor merge_into eine Dublette aus einem fremden Thema erst
  # „übernehmen" wie bei find_or_create — in ein Thema des Ziels, in das der
  # Handelnde schreibt. Nur Personen/Organisationen, nur wenn
  # das Ziel beschreibbar ist. Danach darf EntityMerge die Dublette in den
  # Papierkorb legen. Rückgabe: ob übernommen wurde.
  def self.fuer_zusammenfuehrung_holen(dublette, ziel, actor)
    # #2874: auch über die Art hinweg (Person-Stub einer Behörde → Organisation),
    # so weit EntityMerge den Wechsel erlaubt.
    return false unless ARTEN.include?(dublette.item_type) && ARTEN.include?(ziel.item_type)
    return false if dublette.writable_by?(actor) || !ziel.writable_by?(actor)
    # Was EntityMerge danach ablehnen würde, nicht vorher übernehmen.
    return false if dublette.uuid == ziel.uuid || dublette.discarded? || ziel.discarded?
    return false unless AccessGate.can?(actor: actor, resource_type: "KnowledgeItem", action: "delete")
    thema = ziel.topics.detect { |t| t.writable_by?(actor) }
    return false unless thema
    thema_dazu(dublette, thema, actor)
    true
  end
end
