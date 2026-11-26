class KnowledgeItem < ApplicationRecord
  self.primary_key = :uuid

  # #602 S1: sichtbar = eigene KIs + KIs an sichtbaren Topics.
  include VisibleVia
  visible_via join: "KnowledgeItemTopic", join_fk: :knowledge_item_uuid,
              primary_key: :uuid

  has_many :knowledge_item_topics, foreign_key: :knowledge_item_uuid,
    primary_key: :uuid, dependent: :destroy
  has_many :topics, through: :knowledge_item_topics

  # Mentions: dieses KI nennt andere Person/Org-KIs ("@-Erwähnungen").
  # Ersetzt das frühere Contact-Modell — Personen/Orgs sind jetzt KIs.
  has_many :knowledge_item_mentions, foreign_key: :knowledge_item_uuid,
    primary_key: :uuid, dependent: :destroy
  has_many :mentioned_kis, through: :knowledge_item_mentions, source: :mentioned

  # #384 Phase 2 (Hans, 2026-05-27): @-Mentions auf App-Nutzer (Actor).
  # Adressierungs-Signal fuer den Dialog-Tab — extrahiert aus dem KI-Body.
  has_many :actor_mentions, foreign_key: :knowledge_item_uuid,
    primary_key: :uuid, dependent: :destroy
  has_many :mentioned_actors, through: :actor_mentions, source: :actor

  # Reverse: KIs, die dieses KI als Person/Org erwähnen.
  has_many :inbound_mentions, class_name: "KnowledgeItemMention",
    foreign_key: :mentioned_uuid, primary_key: :uuid, dependent: :destroy
  has_many :mentioning_kis, through: :inbound_mentions, source: :knowledge_item

  # Tasks/Communications, die dieses Person/Org-KI erwähnen.
  has_many :task_mentions, foreign_key: :mentioned_uuid, primary_key: :uuid, dependent: :destroy
  has_many :mentioning_tasks, through: :task_mentions, source: :task

  has_many :communication_mentions, foreign_key: :mentioned_uuid, primary_key: :uuid, dependent: :destroy
  has_many :mentioning_communications, through: :communication_mentions, source: :communication

  # Awaitings, die auf dieses Person-KI warten.
  has_many :awaitings, foreign_key: :contact_uuid, primary_key: :uuid, dependent: :nullify

  has_many :outgoing_references, class_name: "KnowledgeItemReference",
    foreign_key: :source_uuid, primary_key: :uuid, dependent: :destroy
  has_many :incoming_references, class_name: "KnowledgeItemReference",
    foreign_key: :target_uuid, primary_key: :uuid, dependent: :nullify

  # #239: typed Wikilink-Beziehungen (Relation-Model). Outgoing = ich
  # bin Source, incoming = ich bin Target. Beide Seiten sind polymorph;
  # source_type/target_type ist "KnowledgeItem".
  has_many :outgoing_relations, ->{ where(source_type: "KnowledgeItem") },
    class_name: "Relation", foreign_key: :source_uuid, primary_key: :uuid,
    dependent: :destroy
  has_many :incoming_relations, ->{ where(target_type: "KnowledgeItem") },
    class_name: "Relation", foreign_key: :target_uuid, primary_key: :uuid,
    dependent: :nullify

  # Affiliations: für Person-KIs die Verbindungen zu Organisationen
  # (Mitarbeiter, Autor, Mitglied …) mit Rolle + Zeitfenster.
  has_many :affiliations_as_person, class_name: "Affiliation",
    foreign_key: :person_uuid, primary_key: :uuid, dependent: :destroy
  has_many :affiliations_as_organization, class_name: "Affiliation",
    foreign_key: :organization_uuid, primary_key: :uuid, dependent: :destroy

  # Relationships: Person-Person (familienähnlich, professionell …).
  # Verzeichnete Beziehungen sind direktional (`from` → `to`); für
  # symmetrische Beziehungen schreibt man beide Richtungen oder nutzt
  # eine Convention im `kind`.
  has_many :outgoing_relationships, class_name: "Relationship",
    foreign_key: :from_uuid, primary_key: :uuid, dependent: :destroy
  has_many :incoming_relationships, class_name: "Relationship",
    foreign_key: :to_uuid, primary_key: :uuid, dependent: :destroy

  # Sub-Org-Hierarchie: ein Org-KI kann ein parent-Org-KI haben.
  # Beispiel: "BigCorp Engineering" mit `parent_org_uuid` auf "BigCorp".
  belongs_to :parent_org, class_name: "KnowledgeItem",
    foreign_key: :parent_org_uuid, primary_key: :uuid, optional: true
  has_many :sub_organizations, class_name: "KnowledgeItem",
    foreign_key: :parent_org_uuid, primary_key: :uuid

  # #1168: Logo einer Person/Org — Referenz auf ein Bild-KI (Briefkopf).
  belongs_to :logo, class_name: "KnowledgeItem",
    foreign_key: :logo_uuid, primary_key: :uuid, optional: true

  # Kontaktdaten für Person/Org-KIs: N E-Mails/Telefone/Adressen,
  # jeweils mit Label. Schema.org-`contactPoint`-inspiriert.
  has_many :contact_points,
    foreign_key: :knowledge_item_uuid, primary_key: :uuid,
    dependent: :destroy

  # #544: ID-Nummern (Kundennummer/Steuernummer/…) dieses Person/Org-KI,
  # optional mit Gegenseite. Plus die Nummern, bei denen dieses KI die
  # vergebende Gegenseite ist (für die beidseitige Anzeige).
  has_many :identifiers,
    foreign_key: :knowledge_item_uuid, primary_key: :uuid,
    dependent: :destroy

  # #532: strukturierte Postadressen (EN16931-tauglich), DB-direkt.
  has_many :postal_addresses, -> { ordered },
    foreign_key: :knowledge_item_uuid, primary_key: :uuid,
    dependent: :destroy
  # #786: Bankverbindungen (mehrere möglich) am Person-/Org-KI.
  has_many :bank_accounts, -> { ordered },
    foreign_key: :knowledge_item_uuid, primary_key: :uuid,
    dependent: :destroy

  # #1073: Adressen mit Gueltigkeitszeitraum — fuer Briefe zaehlt nur, was
  # am Stichtag gilt. Die frühere Anschrift bleibt am KI stehen (Historie),
  # darf aber nie automatisch adressiert werden.
  #
  # KEIN Fallback auf abgelaufene Adressen (Hans, 2026-07-21): ist am Stichtag
  # keine gueltig, bleibt die Auswahl leer. Ein leeres Adressfeld ist genau
  # das Signal, dass etwas fehlt — eine stillschweigend eingesetzte veraltete
  # Anschrift sieht richtig aus und geht falsch raus. Bestandsdaten ohne
  # Zeitraum sind unbefristet, sie trifft das nicht.
  def current_addresses(on = Date.current)
    postal_addresses.select { |a| a.current?(on) }
  end

  # Primäradresse fürs Dokument: bevorzugt billing, sonst erste — jeweils
  # unter den am Stichtag gueltigen.
  def primary_address(on = Date.current)
    addrs = current_addresses(on)
    addrs.detect(&:billing) || addrs.first
  end

  # #622: Versandanschrift fürs DIN-Fenster — bevorzugt die als
  # Postadresse markierte (Postfach etc.), sonst die primäre.
  def mailing_address(on = Date.current)
    current_addresses(on).detect(&:post?) || primary_address(on)
  end

  # #664: Zeichen, die die Wikilink-Ziel-Syntax brechen (s. WIKILINK_RE).
  WIKILINK_UNSAFE_TITLE = /[\[\]|#^]/

  # #664 (Hans, 2026-06-13): Wikilink mit Block-Anker, der AUCH bei
  # Titeln mit `|` `#` etc. trägt. YouTube-Titel enthalten oft ein `|`
  # (z. B. „… | Jaron Lanier") — `[[Titel^anker]]` zerlegte der Parser
  # dann am `|` (Alias-Trenner), der Anker landete im Alias und der Link
  # brach (klick → neues KI). Sichere Titel als `[[Titel^anker]]`;
  # unsichere als `[[uuid^anker|Titel]]` (UUID-Target trägt immer).
  def anchor_wikilink(anchor, alias_text: nil)
    display = alias_text.to_s.strip.presence
    if title.to_s.match?(WIKILINK_UNSAFE_TITLE)
      "[[#{uuid}^#{anchor}|#{display || title}]]"
    elsif display
      "[[#{title}^#{anchor}|#{display}]]"
    else
      "[[#{title}^#{anchor}]]"
    end
  end
  has_many :identifiers_as_counterparty, class_name: "Identifier",
    foreign_key: :counterparty_uuid, primary_key: :uuid,
    dependent: :nullify

  # Provenance: aus welchem InboxItem wurde dieses KI erzeugt? Optional.
  belongs_to :inbox_item, optional: true

  # Wer hat das KI angelegt. Optional, weil Bestände vor der creator-
  # Migration durch Backfill aus Git-Log nachgezogen werden und nicht
  # immer zuordenbar sind.
  belongs_to :creator, class_name: "Actor", optional: true

  # Bibliographische Quelle, die dieses KI zitiert (eine Notiz handelt
  # VON einer Quelle). locator_label/value strukturieren die Stelle
  # ("Rn. 14", "S. 33", "§ 3 Abs. 2").
  belongs_to :bib_source, class_name: "Source", optional: true

  # Wenn dieses KI eine Person/Org ist, kann es als Creator/Author auf
  # Quellen verweisen — das ist die Rückseite der SourceCreator-Tabelle.
  has_many :authored_source_links, class_name: "SourceCreator",
    foreign_key: :knowledge_item_uuid, primary_key: :uuid, dependent: :destroy
  has_many :authored_sources, through: :authored_source_links, source: :source

  # Klassifikation nach Beziehung zur Source statt nach Medium:
  #   - whole-source mit Volltext   → :transcript
  #   - whole-source paraphrasiert  → :abstract
  #   - excerpt wörtlich            → :direct_quote
  #   - excerpt paraphrasiert       → :indirect_quote
  #   - intern, frei                → :note
  #   - intern, an KI verankert     → :comment
  #
  # `:transcript` trägt sowohl die ehemaligen `web_clip`-MDs (Web-Volltext,
  # Whisper-Transkripte) als auch die ehemaligen `document`-Attachments
  # (PDF/Binary; file_path zeigt dann auf die Datei statt auf eine MD).
  # Bestand-MDs mit alten type-Strings (web_clip, ai_chat, quote, document)
  # werden vom Indexer transparent gemappt; ein einmaliges Backfill-Skript
  # schreibt das Frontmatter beim ersten Lauf um.
  enum :item_type, {
    note:           0,
    abstract:       1,  # ehemals ai_chat
    transcript:     2,  # ehemals web_clip; trägt jetzt auch PDF-Attachments
    direct_quote:   3,  # ehemals quote
    # Wert 4 (ehemals document) wandert auf transcript (2) per Migration.
    comment:        5,
    person:         6,
    organization:   7,
    doc:            8,  # Doku/Bedienungsanleitung — eigener Sidebar-Tab.
                        # `:doc` statt `:manual`, weil `source`-Enum auf
                        # KI bereits einen Wert `manual` hat (Provenance).
    indirect_quote: 9,
    synthesis:     10,  # #155 Phase 5b: Synthese-Notiz fuer ein Recherche-
                        # Topic. Agent schreibt initial, Mensch korrigiert
                        # punktuell. Display: research_question des
                        # zugeordneten Topics als Header.
    reply:         11,  # #384 Phase 3a (Hans, 2026-05-27): Dialog-
                        # Beitrag. parent_type+parent_id_int/parent_uuid
                        # zeigen auf den Eltern-Datensatz (KI oder Task).
                        # Titel optional — UI zeigt @author · zeit.
    image:         12   # #609 v3 (Hans): Bild-KIs als eigener Typ — filterbar.
  }

  # #705 (Hans, 2026-06-15): Body als Markdown (default) oder als HTML
  # rendern (sandboxed iframe). render_html?/render_markdown?,
  # render_html!/render_markdown!.
  enum :render_mode, { markdown: "markdown", html: "html" }, prefix: :render

  # #384 Phase 3a (Hans, 2026-05-27): Polymorphes Parent fuer
  # Reply-KIs. Tasks haben numerische id, KIs haben uuid — wir halten
  # beide getrennt, damit die FK-Indizes ordentlich greifen.
  scope :replies,           -> { where(item_type: :reply) }
  # #436 (Hans, 2026-06-01): Reply-KIs sind transaktionale Dialog-Beitraege
  # und sollen NICHT in den normalen Wissens-Browse-Listen auftauchen (sie
  # erben die Topics ihrer Parent-Task und tauchten dadurch z.B. im Topic-
  # Wissens-Tab auf). KEIN default_scope — Reply-Rendering/Editing/replies_for
  # und der Diskussions-Tab brauchen sie weiterhin; daher explizit an den
  # Browse-Queries.
  scope :non_reply,         -> { where.not(item_type: :reply) }
  # #932 (Hans): Browse-Listen „Wissen" zeigen echte Wissens-Items. Personen
  # und Organisationen haben eigene Reiter/Sektionen (Personen-Tab) und gehören
  # NICHT in die Wissens-Liste; Reply-KIs ebenso raus. Gleiches Ausschluss-
  # muster wie in der Volltextsuche (search_controller, persons/orgs = eigene
  # Kontakt-Sektion).
  scope :browsable,         -> { where.not(item_type: [:person, :organization, :reply]) }
  scope :published_replies, -> { replies.where.not(published_at: nil) }
  scope :draft_replies,     -> { replies.where(published_at: nil) }
  # Welche Antworten ein Leser sieht: veröffentlichte, dazu seine eigenen
  # Entwürfe. EINE Stelle für replies_for und die Nebenfaden-Zählung (#2278).
  scope :sichtbar_fuer_leser, ->(viewer) {
    viewer ? where("published_at IS NOT NULL OR creator_id = ?", viewer.id) : where.not(published_at: nil)
  }

  # #2278: Nebenfäden. Eine Antwort kann selbst Antworten haben (parent_type
  # „KnowledgeItem“, parent_uuid = die Antwort). Zählt je Antwort, wie viele
  # der Leser im Nebenfaden sieht — EINE Abfrage für die ganze Liste.
  def self.nebenfaden_zahlen(antworten, viewer:)
    uuids = antworten.map(&:uuid)
    return {} if uuids.empty?
    replies.where(parent_type: "KnowledgeItem", parent_uuid: uuids, bezug_anker: nil)
           .sichtbar_fuer_leser(viewer).group(:parent_uuid).count
  end

  # #2278 R3: Alle Antworten an einem Elternteil (Aufgabe oder KI), gleich ob
  # Hauptstrom oder an einer Stelle — EINE Stelle für die Fremdschlüssel-Wahl.
  def self.antworten_an(parent)
    if parent.is_a?(Task)
      replies.where(parent_type: "Task", parent_id_int: parent.id)
    else
      replies.where(parent_type: "KnowledgeItem", parent_uuid: parent.uuid)
    end
  end

  # #2512: Der jüngste gespeicherte, noch nicht veröffentlichte Entwurf von
  # `actor` im Hauptstrang von `parent` — die Antwort-Card bearbeitet ihn weiter,
  # statt neben ihm eine zweite Antwort anzufangen.
  def self.offener_entwurf(parent, actor)
    return nil unless actor
    antworten_an(parent).where(published_at: nil, creator_id: actor.id, bezug_anker: nil)
                        .order(created_at: :desc).first
  end

  # #2278 R3: Fäden an Stellen eines Elternteils — { anker => Anzahl }, so wie
  # der Leser sie sieht.
  def self.stellen_zahlen(parent, viewer:)
    antworten_an(parent).where.not(bezug_anker: nil)
                        .sichtbar_fuer_leser(viewer).group(:bezug_anker).count
  end

  # #2278 R3: Schlüssel eines Elternteils für DOM-ids und Broadcast-Ziele.
  def self.faden_schluessel(parent)
    parent.is_a?(Task) ? "task-#{parent.id}" : parent.uuid
  end

  # #2278 (Hans: „Bei Nebenfäden ist nicht immer ganz klar, was der
  # Startpunkt war."): Der markierte Wortlaut einer Stelle, aus dem QUELLTEXT
  # des Elternteils (`==Text==^anker`, optional mit Farbe `==gelb|Text==`).
  # Eine Regel für Fadenkopf und Auslagern (GespraechUmbau) — nicht aus dem
  # gerenderten HTML, weil die frisch angelegte Zeile (`zeile=1`) ohne es
  # gezeichnet wird. nil, wenn die Markierung nicht (mehr) im Text steht.
  def self.stellen_zitat(parent, anker)
    return nil if anker.blank?
    m = faden_text(parent).match(/==(?:\w+[|:])?((?:[^=]|=(?!=))+?)==\^#{Regexp.escape(anker)}/)
    m && m[1].squish.presence
  end

  # #2278/#2321: Der Quelltext, in dem die Stellen-Markierungen eines
  # Elternteils stehen — Beschreibung einer Aufgabe, Text eines Eintrags.
  def self.faden_text(parent)
    parent.is_a?(Task) ? parent.description.to_s : parent.body.to_s
  end

  # #2321: Position einer Stelle im Quelltext (für „nach Auftreten"); nil,
  # wenn die Markierung nicht (mehr) im Text steht.
  def self.stellen_position(parent, anker)
    faden_text(parent).index(/==\^#{Regexp.escape(anker.to_s)}(?![\w-])/)
  end

  # #2278: Kurzer Klartext-Anfang einer Antwort für den Kopf ihres
  # Nebenfadens (Markdown-Zeichen und Markierungen entfernt).
  def anriss(laenge = 50)
    zeile = body.to_s.lines.map(&:strip).find(&:present?).to_s
    zeile.gsub(/==(?:\w+[|:])?(.*?)==(\^[\w-]+)?/, '\1').gsub(/[*_`#>\[\]]/, "").squish
         .truncate(laenge, separator: " ")
  end

  # #2278: Die Aufgabe, zu deren Gespräch eine Antwort gehört — auch wenn sie
  # in einem Nebenfaden steht (Antwort auf Antwort auf … eine Aufgabe).
  # nil, wenn der Faden an einem Wissenseintrag hängt.
  def faden_aufgabe
    knoten = self
    10.times do
      return nil unless knoten&.reply?
      return Task.find_by(id: knoten.parent_id_int) if knoten.parent_type == "Task"
      return nil unless knoten.parent_type == "KnowledgeItem"
      knoten = KnowledgeItem.find_by(uuid: knoten.parent_uuid)
    end
    nil
  end

  # #2278 R3: Wurzel des Gesprächs — das erste Elternteil, das keine Antwort
  # ist (Aufgabe oder Wissenseintrag). Die Card dieser Wurzel abonniert die
  # Live-Updates (turbo_stream_from task / item); Antworten in Nebenfäden
  # müssen DORTHIN senden, sonst kommt bei anderen offenen Fenstern nichts an.
  def faden_wurzel
    knoten = self
    10.times do
      eltern = knoten.parent
      return eltern unless eltern.is_a?(KnowledgeItem) && eltern.reply?
      knoten = eltern
    end
    nil
  end

  # #2278: Steht die Antwort in einem Nebenfaden, also unter einer Antwort?
  def im_nebenfaden?
    reply? && parent_type == "KnowledgeItem" &&
      KnowledgeItem.replies.exists?(uuid: parent_uuid)
  end

  def nebenfaden_umhaengen
    return if mit_gespraech
    KnowledgeItem.replies.where(parent_type: "KnowledgeItem", parent_uuid: uuid)
                 .update_all(parent_type: parent_type, parent_id_int: parent_id_int,
                             parent_uuid: parent_uuid, bezug_anker: bezug_anker, updated_at: Time.current)
  end

  def antwort_datei_entfernen
    return if file_path.blank?
    voll = FileProxy::BASE_PATH.join(file_path)
    return unless File.exist?(voll)
    File.delete(voll)
    FileProxy::GitRepo.commit(actor: Current.actor, file_path: file_path, message: "Antwort gelöscht") if Current.actor
  rescue StandardError => e
    Rails.logger.warn("KnowledgeItem#antwort_datei_entfernen #{uuid}: #{e.class}: #{e.message}")
  end

  # Returnt das Eltern-Objekt (Task / KnowledgeItem / …) oder nil.
  def parent
    case parent_type
    when "Task"          then Task.find_by(id: parent_id_int)
    when "KnowledgeItem" then KnowledgeItem.find_by(uuid: parent_uuid)
    end
  end

  # #1675: Eine Antwort ist sichtbar, wenn ihr Gespräch es ist. Sie erbt zwar
  # beim Anlegen die Themen ihrer Aufgabe, aber nur als Momentaufnahme — hängt
  # die Aufgabe später an einem anderen Thema oder an gar keinem (Privates),
  # stimmt die eigene Verknüpfung nicht mehr. Die Antworten-Liste zeigt ohnehin
  # alles unter dem Elternobjekt; die Einzelfrage muss dasselbe sagen. Deshalb
  # zählt zusätzlich der Weg nach oben bis zum Gesprächsanfang.
  # #2295: Dieselbe Regel für die LISTEN (set_item, Lader, Suche): Antworten
  # kommen nicht über ihre eigenen Themen in den Scope, sondern über eine
  # sichtbare Gesprächswurzel — rekursiv, weil Nebenfäden geschachtelt sind
  # (Antwort auf Antwort auf … Aufgabe). Eigene Antworten sieht der Autor immer.
  def self.sichtbar_fuer(actor)
    basis = super
    return basis if actor.nil? || actor.visibility_exempt?
    reply = item_types[:reply]
    tasks = Task.visible_to(actor).select(:id).to_sql
    kis   = basis.where.not(item_type: reply).select(:uuid).to_sql
    where.not(item_type: reply).merge(basis)
      .or(where(item_type: reply, creator_id: actor.id))
      .or(where(item_type: reply).where("knowledge_items.uuid IN (#{antworten_unter_sql(tasks, kis)})"))
  end

  # Alle Antworten, deren Gesprächswurzel eine der genannten Aufgaben oder
  # einer der genannten Einträge ist — rekursiv durch die Nebenfäden. Beide
  # Argumente sind fertige SQL-Unterabfragen (`…select(:id).to_sql`), nie
  # Text von außen. Gebraucht von der Sichtbarkeit (oben) und von den
  # Suchbereichen „Projekt“ und „Stack“ (#2491): eine Stelle, eine Regel.
  def self.antworten_unter_sql(tasks_sql, kis_sql)
    reply = item_types[:reply].to_i
    <<~SQL.squish
      WITH RECURSIVE faden(uuid) AS (
        SELECT k.uuid FROM knowledge_items k
         WHERE k.item_type = #{reply}
           AND ((k.parent_type = 'Task' AND k.parent_id_int IN (#{tasks_sql}))
             OR (k.parent_type = 'KnowledgeItem' AND k.parent_uuid IN (#{kis_sql})))
        UNION
        SELECT k.uuid FROM knowledge_items k JOIN faden f ON k.parent_uuid = f.uuid
         WHERE k.item_type = #{reply} AND k.parent_type = 'KnowledgeItem'
      ) SELECT uuid FROM faden
    SQL
  end

  # #2295 (Testaudit, gemessen): Die Momentaufnahme war ein Leck. Nach dem
  # Umhängen der Aufgabe sah ein Mitglied des ALTEN Themas die Aufgabe nicht
  # mehr (404), las aber den Nebenfaden ihrer Antwort (200) und schrieb hinein
  # (302). Umgekehrt haben Agenten-Antworten aus der Schnittstelle gar keine
  # Themen, und ein Mitglied bekam unter ihnen 403. Deshalb entscheidet für
  # Antworten jetzt NUR die Gesprächswurzel (Aufgabe oder oberster
  # Wissenseintrag); die eigenen Themen bleiben für die Listen.
  def visible_to?(actor)
    return super unless reply?
    return true if actor&.visibility_exempt?
    wurzel = faden_wurzel
    return super unless wurzel.respond_to?(:visible_to?)   # Elternteil fehlt (verwaist)
    wurzel.visible_to?(actor)
  end

  # #2295: Schreibrecht an einer Antwort = Schreibrecht an der Wurzel. Die
  # eigene Antwort bleibt dem Autor (Bearbeiten/Löschen, siehe editable_by?).
  def writable_by?(actor)
    return super unless reply?
    return true if actor.nil? || actor.visibility_exempt?
    return true if creator_id == actor.id
    wurzel = faden_wurzel
    return super unless wurzel.respond_to?(:writable_by?)
    wurzel.writable_by?(actor)
  end

  # #2295 (Testaudit, gemessen): Eine gelöschte Antwort ließ ihren Nebenfaden
  # verwaist zurück (Kinder zeigten auf eine uuid, die es nicht mehr gab — in
  # keiner Liste mehr sichtbar), und ihre Datei blieb liegen, sodass der
  # nächste Indexer-Lauf sie neu anlegte. Jetzt: Die Kinder rücken an die
  # Stelle der gelöschten Antwort (Hans: umhängen, nicht löschen), die Datei
  # geht mit. Wird das ganze Gespräch gelöscht (Task#destroy), setzt die
  # Aufgabe `mit_gespraech`, dann wird nichts umgehängt.
  attr_accessor :mit_gespraech
  before_destroy :nebenfaden_umhaengen, if: :reply?
  after_destroy  :antwort_datei_entfernen, if: :reply?

  # Alle Antworten des Gesprächs unter diesem Knoten, Kinder vor Eltern —
  # auch Entwürfe. Für das Löschen eines ganzen Gesprächs.
  def self.gespraech_unter(parent)
    ebene = antworten_an(parent).to_a
    alle  = []
    10.times do
      break if ebene.empty?
      alle.concat(ebene)
      ebene = replies.where(parent_type: "KnowledgeItem", parent_uuid: ebene.map(&:uuid)).to_a
    end
    alle.reverse
  end

  # #232/#564: Live-Updates fuer Antworten — Callbacks + Methoden liegen
  # gesammelt in KnowledgeItem::ReplyBroadcasts.
  include ReplyBroadcasts

  # #428 Phase 2 (Hans, 2026-05-31): tags-Array <-> zentrale Tag-Registry +
  # taggings synchron halten (KI-Tags kommen aus dem Frontmatter via Indexer,
  # landen aber in der tags-Spalte — der Hook greift also auch dort).
  after_save    :sync_taggings, if: :saved_change_to_tags?
  after_destroy :remove_taggings

  def sync_taggings  = TagSync.sync_ki(self)
  def remove_taggings
    Tagging.where(taggable_type: "KnowledgeItem", taggable_uuid: uuid).delete_all
  end

  # Reply-KIs bekommen eine User-facing Anzeige aus Autor + Zeit;
  # title bleibt nullable. Wenn doch ein Title gesetzt ist, gewinnt der.
  def display_label
    return title if title.present?
    return nil unless reply?
    author = creator&.name || "Unbekannt"
    time   = (published_at || created_at)&.strftime("%d.%m. %H:%M") || ""
    "#{author} · #{time}"
  end

  # Reply-KI ist editierbar solange der eigene Author dran ist UND noch
  # keine fremde Reply spaeter im selben Parent gepostet hat.
  # Hans-Spec (2026-05-27): „editierbar bis Antwort\".
  # #536 (Hans, 2026-06-10): Löschen ist von der „editierbar bis Antwort"-
  # Regel ENTKOPPELT — eigene Beiträge sind IMMER löschbar (Datenhygiene,
  # z.B. versehentlich gepostetes Secret). Bearbeiten bleibt eingefangen,
  # weil ein nachträglicher Edit den Kontext späterer Antworten verfälschen
  # kann; eine Löschung ist dagegen sichtbar und ehrlich.
  def deletable_by?(actor)
    return false unless actor
    return true  unless reply?
    creator_id == actor.id
  end

  def editable_by?(actor)
    return false unless actor
    return true  unless reply?
    return false if creator_id != actor.id
    # #522 (Hans, 2026-06-06): Eigene Entwürfe sind IMMER bearbeit-, lösch- und
    # veröffentlichbar — sie sind nicht Teil des Diskurses (nur der Autor sieht
    # sie), also darf eine spätere fremde Antwort sie nicht „einfangen". Ohne
    # diese Zeile blockierte die „editierbar bis Antwort"-Regel unten den
    # Entwurf, sobald jemand danach gepostet hatte (= der gemeldete Bug).
    return true  if published_at.nil?
    return true  if parent_type.blank?
    fk_col, fk_val = parent_type == "Task" ? [:parent_id_int, parent_id_int] : [:parent_uuid, parent_uuid]
    return true if fk_val.blank?
    KnowledgeItem.replies
                 .where(parent_type: parent_type, fk_col => fk_val)
                 .where("created_at > ?", created_at)
                 .where.not(creator_id: actor.id)
                 .none?
  end

  # Reply-Liste eines Eltern-Datensatzes (Task / KnowledgeItem),
  # chronologisch aufsteigend. Drafts NUR fuer den Autor selbst.
  # #2278 R3: `anker` — nil = Hauptstrom (bzw. Nebenfaden an der ganzen
  # Antwort), gesetzt = der Faden an der markierten Stelle `^anker`.
  def self.replies_for(parent, viewer: nil, anker: nil)
    scope = antworten_an(parent).where(bezug_anker: anker.presence).sichtbar_fuer_leser(viewer)
    # #522 (Hans, 2026-06-06): Eigene Entwürfe ans Ende des Threads — erst die
    # veröffentlichten Antworten, danach die Drafts. So ist ein Entwurf nie
    # zwischen späteren fremden Antworten „vergraben".
    # #522-Nachklapp: Veröffentlichte Antworten nach published_at sortieren,
    # NICHT nach created_at. Ein früh erstellter, spät veröffentlichter Entwurf
    # tritt erst beim Veröffentlichen in den Diskurs ein und gehört dann an
    # seine Veröffentlichungs-Position (Thread-Ende), nicht zurück an die alte
    # Entwurfsstelle. Drafts (published_at NULL) bleiben via COALESCE nach
    # created_at sortiert und durch das NULL-Kriterium ganz hinten.
    #
    # `.to_a`: Der Order ist roher Arel-SQL und damit NICHT umkehrbar. Alle
    # Aufrufer konsumieren das Ergebnis als Liste und rufen u.a. `.last(2)`
    # auf — auf einer Relation würde das `reverse_order` triggern und einen
    # ActiveRecord::IrreversibleOrderError werfen (500 beim Rendern jeder
    # Antworten-Sektion). Als Array ist `.last(2)` reines Ruby. (#523-Nachklapp)
    scope.order(Arel.sql("(published_at IS NULL), COALESCE(published_at, created_at)")).to_a
  end

  validates :uuid, presence: true, uniqueness: true
  # #384 Phase 3a: Reply-KIs sind titel-los, Identifikation ueber
  # Autor + Zeitstempel (siehe display_label). Andere item_types
  # behalten den Title-Pflicht-Check.
  validates :title, presence: true, unless: :reply?
  validates :file_path, presence: true, uniqueness: true
  validates :content_hash, presence: true

  # Soft-Delete: discard! statt destroy! — Default-Scope blendet
  # gelöschte aus, with_discarded/discarded gibt sie wieder her.
  # FileProxy.destroy/restore kümmern sich um die Markdown-Datei.
  default_scope { where(deleted_at: nil) }
  scope :with_discarded, -> { unscope(where: :deleted_at) }
  scope :discarded,      -> { with_discarded.where.not(deleted_at: nil) }

  def discard!
    update!(deleted_at: Time.current)
  end

  def undiscard!
    update!(deleted_at: nil)
  end

  def discarded?
    deleted_at.present?
  end

  # ─── Supersession (#460, Hans 2026-06-04) ────────────────────────────
  # Achse B der Versionierung: ein neues KI löst ein altes ab. Erstklassig
  # (Spalte, kein Relation-Modell), aber bewusst NICHT im default_scope —
  # „frühere Versionen bleiben erhalten und auffindbar". Listen/Suche
  # blenden Abgelöste per `not_superseded` aus, mit Toggle.
  belongs_to :superseded_by_actor, class_name: "Actor", optional: true

  scope :not_superseded, -> { where(superseded_by_uuid: nil) }
  scope :only_superseded, -> { where.not(superseded_by_uuid: nil) }

  def superseded?
    superseded_by_uuid.present?
  end

  # Das ablösende (neue) KI.
  def superseded_by
    return nil if superseded_by_uuid.blank?
    KnowledgeItem.find_by(uuid: superseded_by_uuid)
  end

  # KIs, die DIESES KI ablösen-… nein: die von diesem KI abgelöst werden,
  # d.h. deren Nachfolger ich bin (Backlink „Löst ab").
  def supersedes
    KnowledgeItem.where(superseded_by_uuid: uuid)
  end

  # Markiert dieses (alte) KI als abgelöst durch `successor`. Setzt die
  # Provenienz-Felder mit. Selbst-Ablösung und Zyklen werden verhindert.
  def mark_superseded_by!(successor, actor: nil)
    raise ArgumentError, "Ein KI kann sich nicht selbst ablösen" if successor.uuid == uuid
    if successor.superseded_by_uuid == uuid
      raise ArgumentError, "Zyklus: das Ziel wird bereits von diesem KI abgelöst"
    end
    update!(superseded_by_uuid: successor.uuid,
            superseded_at: Time.current,
            superseded_by_actor: actor)
  end

  def clear_supersession!
    update!(superseded_by_uuid: nil, superseded_at: nil, superseded_by_actor: nil)
  end

  scope :notes,           -> { where(item_type: :note) }
  # #766/#1036: Vorlagen-KIs — Notiz mit Tag "vorlage:<typ>" (brief, nda,
  # lastschrift, email). Älteste zuerst; bei Dokumenten zieht die erste.
  scope :templates_for,   ->(kind) { notes.where("? = ANY(tags)", "vorlage:#{kind}").order(:created_at) }
  scope :comments,        -> { where(item_type: :comment) }
  scope :abstracts,       -> { where(item_type: :abstract) }
  scope :transcripts,     -> { where(item_type: :transcript) }
  scope :direct_quotes,   -> { where(item_type: :direct_quote) }
  scope :indirect_quotes, -> { where(item_type: :indirect_quote) }
  scope :quotes,          -> { where(item_type: [:direct_quote, :indirect_quote]) }
  scope :persons,         -> { where(item_type: :person) }
  scope :organizations,   -> { where(item_type: :organization) }
  scope :syntheses,       -> { where(item_type: :synthesis) }
  scope :persons_and_orgs, -> { where(item_type: [:person, :organization]) }
  # #532: eigene Rechtssubjekte, aus denen Rechnungen ausgestellt werden.
  scope :issuers,          -> { where(issuer: true) }

  # Title-Lookup case-insensitive — sehr häufig (Wikilink-Auflösung,
  # Resolver, Importer). Vorher 6x als inline `where("lower(title) = ?", …)`.
  scope :by_title_ci, ->(title) { where("lower(title) = ?", title.to_s.strip.downcase) }

  # #840: Gibt es Kommunikation mit dieser Person? Steuert den blauen
  # Zustand des Haupt-Icons. Einzel-Query (indexierter EXISTS); in Listen
  # den gebatchten Set bauen und `known_via_comm:` explizit übergeben,
  # statt diese Methode pro Zeile aufzurufen (N+1).
  def known_via_communication?
    CommunicationMention.where(mentioned_uuid: uuid).exists?
  end

  # Anzeigename: Person → "Vorname Nachname", sonst Titel.
  def display_name
    if person?
      [first_name, last_name].compact_blank.join(" ").presence || title
    else
      title
    end
  end

  # #1677 (aus immoOS #1656 übernommen; Hans dort): „Könnte man die
  # Personenliste auch nach Nachname, Vorname anzeigen und sortieren lassen?" —
  # die Listenform des Namens.
  #
  # Ohne erfassten Nachnamen bleibt es beim Titel. Ihn aus dem Titel zu raten
  # (letztes Wort = Nachname) ginge bei „Dr. Anna von Müller" oder bei einer
  # Organisation in der Personenliste schief; ein falsch einsortierter Name ist
  # schlimmer als einer in der gewohnten Reihenfolge.
  def listenname(nachname_zuerst: false)
    return display_name unless nachname_zuerst && person? && last_name.present?

    [last_name, first_name.presence].compact.join(", ")
  end
end
