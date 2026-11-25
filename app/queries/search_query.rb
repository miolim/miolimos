# #1321 (Hans, 2026-08-07): DIE eine Definition dessen, was „Suche" in
# miolimOS bedeutet. Vorher lag sie inline im SearchController und kannte nur
# fünf Sammlungen — Dokumente, Rechnungen, Themen, Quellen, Wiedervorlagen und
# Inbox waren gar nicht auffindbar, Kommunikation nur über den Betreff. Das
# Dropdown (SearchController#index) und die Ergebnis-Card (#list_card/#section)
# lesen beide hier; eine neue Sammlung wird genau EINMAL eingetragen.
#
# Volltext (Postgres FTS über search_vector + ts_rank_cd + ts_headline) gibt es
# nur für Tasks und KnowledgeItems — die beiden großen Tabellen. Alle anderen
# Sammlungen sind klein (< 200 Zeilen in Prod), dort reicht LOWER(…) LIKE;
# ein tsvector samt Trigger wäre Aufwand ohne Gegenwert. Der Snippet-Ausschnitt
# entsteht für sie in Ruby (#excerpt_html) statt über ts_headline.
#
# #602 S1: JEDE Sammlung läuft durch ihren visible_to-Scope. Ausnahme mit
# Ansage: Source kennt keinen — Quellen sind in miolimOS global (kein
# Topic-Bezug, kein visible_via). Bekommt Source je Sichtbarkeit, greift der
# Scope hier automatisch, sobald er existiert.
class SearchQuery
  MIN_LENGTH = 2
  # Zeilen je Sektion, die die Ergebnis-Card zunächst lädt (#1321).
  PAGE_SIZE  = 20

  # Reihenfolge = Reihenfolge im Dropdown UND in der Ergebnis-Card. Hans zu
  # #1321: „wie heute" — die fünf bekannten Sektionen zuerst, die neuen dahinter.
  SECTIONS = %i[
    tasks contacts communications knowledge_items replies
    documents invoices topics sources awaitings inbox_items
  ].freeze

  # Sammlungen mit Postgres-Volltext (search_vector). Nur die bekommen
  # ts_rank_cd-Sortierung und ts_headline-Snippets.
  FTS_SECTIONS = %i[tasks contacts knowledge_items replies].freeze

  # Payload = base64url(suchbegriff), siehe SearchController-Kopf.
  BadPayload = Class.new(StandardError)

  # #2491 (Hans): Die Suche hat einen BEREICH — alles, das aktuelle Projekt
  # oder nur die offenen Cards. Er reist als zweiter, durch einen Punkt
  # abgesetzter Teil im Payload mit (`<b64 begriff>.<b64 bereich>`); der Punkt
  # kommt im base64url-Alphabet nicht vor, alte Payloads ohne Punkt bleiben
  # gültig und heißen „alles“. Der Bereich selbst ist ein kurzer Text:
  #
  #   p:<slug>            Projekt (Thema) mit diesem Slug
  #   s:<id>,<id>,…       die Cards mit diesen Stack-Kennungen
  #
  # Die Card-Menge steht damit IM Payload: Die Ergebnis-Card eines
  # Stack-Bereichs bleibt bei den Cards, die beim Suchen offen waren, auch
  # wenn der Stack sich danach ändert (sie selbst kommt ja hinzu).
  BEREICHE     = %i[alles projekt stack].freeze
  MAX_KARTEN   = 100

  def self.encode_payload(query, bereich = nil)
    teil = Base64.urlsafe_encode64(query.to_s, padding: false)
    bereich.present? ? "#{teil}.#{Base64.urlsafe_encode64(bereich.to_s, padding: false)}" : teil
  end

  # Nur der Suchbegriff (der Teil vor dem Punkt).
  def self.decode_payload(payload)
    teil_lesen(payload.to_s.split(".", 2).first)
  end

  # [begriff, bereich-oder-nil]
  def self.payload_zerlegen(payload)
    begriff, bereich = payload.to_s.split(".", 2)
    [teil_lesen(begriff), bereich.presence && teil_lesen(bereich)]
  end

  def self.aus_payload(payload, actor:)
    begriff, bereich = payload_zerlegen(payload)
    new(begriff, actor: actor, bereich: bereich)
  end

  # Aus den Formularfeldern des Suchschlitzes (`bereich`, `projekt`, `karten`)
  # den Bereichstext bauen. Unbekanntes und Unvollständiges heißt „alles“.
  def self.bereich_text(art:, projekt: nil, karten: nil)
    case art.to_s
    when "projekt" then projekt.present? ? "p:#{projekt}" : nil
    when "stack"   then karten.present?  ? "s:#{karten}"  : nil
    end
  end

  def self.teil_lesen(teil)
    raw = begin
      Base64.urlsafe_decode64(teil.to_s)
    rescue ArgumentError
      raise BadPayload
    end
    # #1058: urlsafe_decode64 liefert BINARY — ohne force_encoding knallen
    # Umlaute im Suchbegriff beim Rendern (Encoding::CompatibilityError).
    raw = raw.dup.force_encoding(Encoding::UTF_8)
    raise BadPayload unless raw.valid_encoding?
    raw
  end
  private_class_method :teil_lesen

  attr_reader :query, :actor, :bereich, :topic, :karten

  # `bereich` ist der Bereichstext (siehe oben) oder nil.
  def initialize(query, actor:, bereich: nil)
    @query   = query.to_s.strip
    @actor   = actor
    @counts  = {}
    @records = {}
    bereich_lesen(bereich.to_s)
  end

  # :alles, :projekt oder :stack
  attr_reader :bereich_art

  def payload = self.class.encode_payload(query, bereich)

  # Die Sammlungen, die es in diesem Bereich gibt. Im Projekt entfällt die
  # Sammlung „Themen“ — das Projekt ist ja schon gewählt.
  def sektionen
    bereich_art == :projekt ? SECTIONS - [:topics] : SECTIONS
  end

  # Unter MIN_LENGTH suchen wir gar nicht — sonst liefert jede zweite
  # Tastatureingabe die halbe Datenbank.
  def blank? = query.length < MIN_LENGTH

  # #1677 (aus immoOS #1654 übernommen; Hans dort): „Wenn ich im Suchfeld in
  # der Topbar nach WEG suche, gibt es keine Treffer bei den Personen."
  #
  # Ursache ist die deutsche Volltext-Konfiguration: „weg" ist dort ein
  # STOPPWORT. `to_tsvector('german', 'WEG Am Speicher 11')` ergibt nur
  # `'11' 'speich'`, und `websearch_to_tsquery('german', 'WEG')` ist LEER. Eine
  # leere Anfrage trifft nichts, in keiner Sektion. Dasselbe gilt für jeden
  # Namensbestandteil, der zufällig ein Funktionswort ist: „Am", „Zum", „Bei".
  #
  # Eine eigene Textsuch-Konfiguration ohne diese Stoppwörter hieße: neues
  # Wörterbuch in der Datenbank, Neuaufbau aller `search_vector` — das steht in
  # keinem Verhältnis. Stattdessen fällt die Suche GENAU DANN, wenn die Anfrage
  # nur aus Stoppwörtern besteht, auf einen Textvergleich zurück. Er ist
  # langsamer, greift aber nur dort, wo der Volltext ohnehin nichts liefern kann.
  def nur_stoppwoerter?
    return @nur_stoppwoerter if defined?(@nur_stoppwoerter)

    @nur_stoppwoerter = ActiveRecord::Base.connection.select_value(
      sql("SELECT websearch_to_tsquery('german', :q)::text = ''", q: query)
    )
  end

  def count(section)
    return 0 if blank?
    @counts[section] ||= scope(section).count
  end

  def counts = sektionen.index_with { |s| count(s) }

  def total = sektionen.sum { |s| count(s) }

  def any? = sektionen.any? { |s| count(s).positive? }

  # Sektionen mit mindestens einem Treffer — die Card zeigt nur die.
  def hit_sections = sektionen.select { |s| count(s).positive? }

  def records(section, limit:)
    return [] if blank?
    @records[[section, limit]] ||= relation(section).limit(limit).to_a
  end

  # Primärschlüssel => Snippet-HTML (mit <mark>). Für FTS-Sammlungen aus
  # ts_headline (eine Query je Sammlung, nicht je Zeile — ts_headline ist
  # teuer), für die LIKE-Sammlungen aus einem Ruby-Ausschnitt.
  def snippets(section, records)
    return {} if records.empty?
    if FTS_SECTIONS.include?(section)
      headline_map(records, headline_sql(section))
    else
      records.index_by(&:id).transform_values { |r| excerpt_html(excerpt_source(section, r)) }
    end
  end

  # #395: Reply-KIs haben keinen eigenen Titel — die Trefferzeile zeigt den
  # Eltern-Datensatz (Task oder KI) und verlinkt auf dessen Anker. Eltern
  # vorab in einem Rutsch laden, nicht je Zeile.
  def reply_parents(replies)
    task_ids = replies.select { |r| r.parent_type == "Task" }.map(&:parent_id_int)
    ki_uuids = replies.select { |r| r.parent_type == "KnowledgeItem" }.map(&:parent_uuid)
    map = {}
    Task.visible_to(actor).where(id: task_ids).each { |t| map[["Task", t.id]] = t } if task_ids.any?
    if ki_uuids.any?
      KnowledgeItem.visible_to(actor).where(uuid: ki_uuids).each { |k| map[["KnowledgeItem", k.uuid]] = k }
    end
    map
  end

  # Escapter Textausschnitt rund um den ersten Treffer, Fundstelle in <mark>.
  # Für die LIKE-Sammlungen, die kein ts_headline haben.
  def excerpt_html(text, window: 60)
    text = text.to_s.tr("\n", " ").squeeze(" ").strip
    return nil if text.blank?
    needle = query.downcase
    at     = text.downcase.index(needle)
    return nil if at.nil?

    from   = [at - window, 0].max
    to     = [at + needle.length + window, text.length].min
    before = ERB::Util.html_escape(text[from...at])
    hit    = ERB::Util.html_escape(text[at, needle.length])
    after  = ERB::Util.html_escape(text[(at + needle.length)...to])
    lead   = from.positive? ? "…" : ""
    trail  = to < text.length ? "…" : ""
    "#{lead}#{before}<mark>#{hit}</mark>#{after}#{trail}".html_safe
  end

  private

  # ── Sammlungen ────────────────────────────────────────────────────────
  # scope(section) ist UNSORTIERT (für count — ein ORDER BY ts_rank_cd in
  # einer Aggregat-Query wirft in Postgres einen GROUP-BY-Fehler);
  # relation(section) legt die Sortierung obendrauf.

  def scope(section) = im_bereich(section, scope_alles(section))

  # ── Bereich (#2491) ───────────────────────────────────────────────────

  def bereich_lesen(text)
    @bereich_art, @bereich, @topic, @karten = :alles, nil, nil, []
    art, rest = text.split(":", 2)
    if art == "p" && rest.present?
      @bereich_art = :projekt
      @bereich     = "p:#{rest}"
      # Unsichtbares oder unbekanntes Projekt: Der Bereich bleibt „Projekt“
      # und findet nichts — nie stillschweigend im ganzen Bestand suchen.
      @topic       = Topic.visible_to(actor).find_by(slug: rest)
    elsif art == "s" && rest.present?
      @bereich_art = :stack
      @karten      = rest.split(",").map(&:strip).reject(&:blank?).uniq.first(MAX_KARTEN)
      @bereich     = "s:#{@karten.join(',')}"
    end
  end

  def im_bereich(section, rel)
    case bereich_art
    when :projekt then im_projekt(section, rel)
    when :stack   then im_stack(section, rel)
    else rel
    end
  end

  # Alles, was am Projekt hängt. Antworten hängen nicht selbst am Projekt,
  # sondern an ihrer Aufgabe oder ihrem Eintrag — sie zählen dazu, wenn ihre
  # Gesprächswurzel dazugehört.
  def im_projekt(section, rel)
    return rel.none unless topic
    tid = topic.id
    case section
    when :tasks           then rel.where(id: TaskTopic.where(topic_id: tid).select(:task_id))
    when :contacts, :knowledge_items
      rel.where(uuid: KnowledgeItemTopic.where(topic_id: tid).select(:knowledge_item_uuid))
    when :replies
      rel.where("knowledge_items.uuid IN (#{KnowledgeItem.antworten_unter_sql(
        TaskTopic.where(topic_id: tid).select(:task_id).to_sql,
        KnowledgeItemTopic.where(topic_id: tid).select(:knowledge_item_uuid).to_sql
      )})")
    when :communications  then rel.where(id: CommunicationTopic.where(topic_id: tid).select(:communication_id))
    when :documents, :invoices then rel.where(topic_id: tid)
    when :sources         then rel.where(id: SourceTopic.where(topic_id: tid).select(:source_id))
    when :awaitings       then rel.where(id: AwaitingTopic.where(topic_id: tid).select(:awaiting_id))
    when :inbox_items     then rel.where(id: InboxItemTopic.where(topic_id: tid).select(:inbox_item_id))
    else rel.none
    end
  end

  # Nur die offenen Einzel-Cards samt ihren Antworten. Listen-Cards zählen
  # nicht (ihre Kennungen beginnen mit `list:` und passen auf keine Zeile
  # hier) — sonst wäre „Stack“ mit einer offenen Aufgabenliste fast „alles“.
  def im_stack(section, rel)
    case section
    when :tasks           then rel.where(id: karten_zahlen("task"))
    when :contacts, :knowledge_items then rel.where(uuid: karten_uuids)
    when :replies
      rel.where("knowledge_items.uuid IN (#{KnowledgeItem.antworten_unter_sql(
        Task.where(id: karten_zahlen("task")).select(:id).to_sql,
        KnowledgeItem.where(uuid: karten_uuids).select(:uuid).to_sql
      )})")
    when :communications  then rel.where(id: karten_zahlen("communication"))
    when :documents       then rel.where(id: karten_zahlen("document"))
    when :invoices        then rel.where(id: karten_zahlen("invoice"))
    when :awaitings       then rel.where(id: karten_zahlen("awaiting"))
    when :inbox_items     then rel.where(id: karten_zahlen("inboxitem"))
    when :sources         then rel.where(slug: karten_rest("src"))
    when :topics          then rel.where(slug: karten_rest("topic"))
    else rel.none
    end
  end

  UUID_FORM = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  # Wissenseinträge und Kontakte stehen mit ihrer bloßen UUID im Stack.
  def karten_uuids = karten.grep(UUID_FORM)

  def karten_rest(praefix)
    karten.filter_map { |k| k.delete_prefix("#{praefix}:") if k.start_with?("#{praefix}:") }
  end

  def karten_zahlen(praefix) = karten_rest(praefix).grep(/\A\d+\z/).map(&:to_i)

  def scope_alles(section)
    case section
    when :tasks           then tasks_scope
    when :contacts        then contacts_scope
    when :communications  then communications_scope
    when :knowledge_items then knowledge_items_scope
    when :replies         then replies_scope
    when :documents       then documents_scope
    when :invoices        then invoices_scope
    when :topics          then topics_scope
    when :sources         then sources_scope
    when :awaitings       then awaitings_scope
    when :inbox_items     then inbox_items_scope
    else raise ArgumentError, "unknown search section #{section.inspect}"
    end
  end

  def relation(section)
    rel = scope(section)
    case section
    when :tasks
      # #481: „#<nr>" stellt die Aufgabe mit dieser Nummer vorne ein.
      rel.order(Arel.sql("#{direct_task_id ? "CASE WHEN tasks.id = #{direct_task_id.to_i} THEN 1 ELSE 0 END DESC, " : ""}ts_rank_cd(search_vector, #{tsq}) DESC, tasks.id DESC"))
    when :contacts
      rel.order(Arel.sql("ts_rank_cd(search_vector, #{tsq}) DESC, LOWER(title)"))
    when :knowledge_items, :replies
      rel.order(Arel.sql("ts_rank_cd(search_vector, #{tsq}) DESC"))
    when :communications  then rel.order(Arel.sql("sent_at DESC NULLS LAST, id DESC"))
    when :documents       then rel.order(Arel.sql("document_date DESC NULLS LAST, id DESC"))
    when :invoices        then rel.order(Arel.sql("document_date DESC NULLS LAST, id DESC"))
    when :topics          then rel.order(Arel.sql("LOWER(name)"))
    when :sources         then rel.order(Arel.sql("LOWER(title)"))
    when :awaitings       then rel.order(follow_up_at: :desc, id: :desc)
    when :inbox_items     then rel.order(created_at: :desc)
    end
  end

  # #1677: Alle Bedingungen hier sind FERTIGE SQL-Strings (über `sql` gebunden)
  # und gehen als EIN Argument an `where`. Vorher stand der — sauber gequotete —
  # Suchtext im SQL-Text NEBEN benannten Bindewerten (`:cp`, `:l`, `?`); Rails
  # hielt dann auch ein `:morgen` IM Suchtext für einen Platzhalter, und die
  # Suche nach „termin :morgen" endete in einer Fehlerseite.
  def tasks_scope
    bedingung = volltext("tasks.title", "tasks.description")
    bedingung += " OR #{sql('tasks.id = :id', id: direct_task_id)}" if direct_task_id
    Task.visible_to(actor).where(bedingung)
  end

  # Personen/Organisationen: Volltext ODER Treffer in einem Kontaktweg
  # (E-Mail, Telefon …) — die stehen in contact_points, nicht im KI-Body.
  def contacts_scope
    KnowledgeItem.visible_to(actor).persons_and_orgs
                 .where("#{volltext('knowledge_items.title', 'knowledge_items.body')} OR " +
                        sql("knowledge_items.uuid IN (:cp)", cp: contact_point_uuids))
  end

  def knowledge_items_scope
    KnowledgeItem.visible_to(actor)
                 .where.not(item_type: [:person, :organization, :reply])
                 .where(volltext("knowledge_items.title", "knowledge_items.body"))
  end

  # #395: Antworten (Reply-KIs) als eigene Sektion. Nur veröffentlichte —
  # Entwürfe bleiben privat.
  def replies_scope
    KnowledgeItem.visible_to(actor)
                 .where(item_type: :reply).where.not(published_at: nil)
                 .where(volltext("knowledge_items.title", "knowledge_items.body"))
  end

  # #1321: vorher nur `subject LIKE` — der Nachrichtentext war unsichtbar.
  def communications_scope
    Communication.visible_to(actor).where(
      "LOWER(COALESCE(subject, '')) LIKE :l OR LOWER(COALESCE(body, '')) LIKE :l", l: like
    )
  end

  # Der Fließtext eines Anschreibens lebt in seiner Body-KI. Ohne den
  # Unterquery wäre ein Brief nur über seinen Betreff auffindbar — und der
  # Textfund erschiene als Wissens-Treffer statt als Dokument.
  def documents_scope
    # #1702: Ihr/Unser Zeichen sind freie Infoblock-Felder (document_fields).
    felder = sql(
      "LOWER(COALESCE(subject, '')) LIKE :l OR LOWER(COALESCE(recipient_label, '')) LIKE :l " \
      "OR id IN (SELECT fieldable_id FROM document_fields WHERE fieldable_type = 'Document' AND LOWER(value) LIKE :l)",
      l: like
    )
    Document.visible_to(actor).where(
      "#{felder} OR body_ki_uuid IN (SELECT uuid FROM knowledge_items " \
      "WHERE #{volltext('knowledge_items.title', 'knowledge_items.body')})"
    )
  end

  def invoices_scope
    Invoice.visible_to(actor).where(
      "LOWER(COALESCE(subject, '')) LIKE :l OR LOWER(COALESCE(number, '')) LIKE :l " \
      "OR id IN (SELECT fieldable_id FROM document_fields WHERE fieldable_type = 'Invoice' AND LOWER(value) LIKE :l)",
      l: like
    )
  end

  def topics_scope
    Topic.visible_to(actor).where(
      "LOWER(name) LIKE :l OR LOWER(slug) LIKE :l OR LOWER(COALESCE(description, '')) LIKE :l", l: like
    )
  end

  def sources_scope
    Source.where(
      "LOWER(title) LIKE :l OR LOWER(slug) LIKE :l OR LOWER(COALESCE(container_title, '')) LIKE :l " \
      "OR LOWER(COALESCE(publisher, '')) LIKE :l OR LOWER(COALESCE(abstract, '')) LIKE :l",
      l: like
    )
  end

  def awaitings_scope
    Awaiting.visible_to(actor).where(
      "LOWER(title) LIKE :l OR LOWER(COALESCE(description, '')) LIKE :l " \
      "OR LOWER(COALESCE(resolution_note, '')) LIKE :l", l: like
    )
  end

  def inbox_items_scope
    InboxItem.visible_to(actor).where(
      "LOWER(COALESCE(title, '')) LIKE :l OR LOWER(COALESCE(raw_content, '')) LIKE :l " \
      "OR LOWER(COALESCE(source_url, '')) LIKE :l", l: like
    )
  end

  # ── Bausteine ─────────────────────────────────────────────────────────

  # websearch_to_tsquery erlaubt natürliche Eingaben: "foo bar",
  # "phrase in anführungszeichen", -ausschluss.
  def tsq
    @tsq ||= ActiveRecord::Base.sanitize_sql_array(["websearch_to_tsquery('german', ?)", query])
  end

  # Volltext-Bedingung mit Rückfallebene (#1654). `spalten` sind die Felder, in
  # denen der Textvergleich sucht, wenn die Volltextsuche ausfällt.
  def volltext(*spalten)
    return "search_vector @@ #{tsq}" unless nur_stoppwoerter?

    spalten.map { |spalte| sql("LOWER(COALESCE(#{spalte}, '')) LIKE :l", l: like) }.join(" OR ").then { |s| "(#{s})" }
  end

  # Fertig gebundenes SQL-Fragment — siehe tasks_scope.
  def sql(fragment, **werte) = ActiveRecord::Base.sanitize_sql_array([fragment, werte])

  def like = @like ||= "%#{query.downcase}%"

  # #481 (Hans, 2026-06-03): „#477" findet die Aufgabe über ihre Nummer,
  # nicht nur über Textfelder. Optionaler Space nach dem #.
  def direct_task_id
    return @direct_task_id if defined?(@direct_task_id)
    m = query.match(/\A#\s*(\d+)\z/)
    @direct_task_id = m && Task.visible_to(actor).where(id: m[1].to_i).pick(:id)
  end

  def contact_point_uuids
    @contact_point_uuids ||= ContactPoint.where("LOWER(value) LIKE ?", like).pluck(:knowledge_item_uuid)
  end

  def headline_sql(section)
    case section
    when :tasks
      "ts_headline('german', coalesce(description, title), #{tsq}, " \
      "'StartSel=<mark>, StopSel=</mark>, MaxFragments=1, MaxWords=20, MinWords=5')"
    when :contacts
      "ts_headline('german', coalesce(body, ''), #{tsq}, " \
      "'StartSel=<mark>, StopSel=</mark>, MaxFragments=1, MaxWords=20, MinWords=5')"
    else
      "ts_headline('german', coalesce(body, ''), #{tsq}, " \
      "'StartSel=<mark>, StopSel=</mark>, MaxFragments=1, MaxWords=25, MinWords=5')"
    end
  end

  def headline_map(records, sql)
    klass = records.first.class
    pk    = klass.primary_key
    ids   = records.map(&pk.to_sym)
    klass.where(pk => ids).pluck(pk, Arel.sql(sql)).to_h
  end

  # Welches Feld eine LIKE-Sammlung für den Snippet-Ausschnitt hergibt —
  # das lange Textfeld, nicht der Titel (der steht schon in der Zeile).
  def excerpt_source(section, record)
    case section
    when :communications then record.body
    when :documents      then record.subject
    when :invoices       then record.subject
    when :topics         then record.description
    when :sources        then record.abstract
    when :awaitings      then record.description.presence || record.resolution_note
    when :inbox_items    then record.raw_content
    end
  end
end
