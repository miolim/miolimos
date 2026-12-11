module Api
  module V1
    class KnowledgeItemsController < BaseController
      ITEM_SERIALIZER = ->(k) do
        {
          uuid: k.uuid, title: k.title, item_type: k.item_type,
          bib_source_slug: k.bib_source&.slug,
          file_path: k.file_path, content_hash: k.content_hash,
          file_created_at: k.file_created_at, file_updated_at: k.file_updated_at,
          indexed_at: k.indexed_at, created_at: k.created_at, updated_at: k.updated_at,
          superseded_by_uuid: k.superseded_by_uuid, superseded_at: k.superseded_at,
          orcid: k.orcid,
          # #2588: markdown | html (html = sandboxed iframe in der Card).
          render_mode: k.render_mode,
          # #708 (Hans): Kontaktdaten von Personen/Organisationen mitliefern —
          # bisher sah der Agent Adresse/Telefon/IDs nicht und meldete „keine
          # Adresse". Bei Nicht-Personen sind die Arrays leer.
          postal_addresses: k.postal_addresses.map { |a|
            { kind: a.kind, line1: a.line1, line2: a.line2.presence,
              postal_code: a.postal_code, city: a.city,
              country: a.country.presence, billing: a.billing,
              # #1073: Gueltigkeitszeitraum, null = offene Grenze.
              valid_from: a.valid_from, valid_until: a.valid_until } },
          contact_points: k.contact_points.map { |c|
            { kind: c.kind, label: c.label.presence, value: c.value } },
          identifiers: k.identifiers.map { |i|
            { label: i.label, value: i.value } },
          # #1850 (aus immoOS #1491): Die IBAN ist keine Kennung mehr, sondern
          # eine Bankverbindung — ohne diesen Zweig wäre sie über die API
          # unsichtbar geworden.
          bank_accounts: k.bank_accounts.map { |b|
            { label: b.label.presence, iban: b.iban, bic: b.bic.presence,
              bank_name: b.bank_name.presence, holder: b.holder.presence } }
        }.merge(
          # #2773: Stammdaten (Vorname, Nachname, Geschlecht, Titel …) bei
          # Personen/Organisationen — dieselbe Liste, die geschrieben wird.
          %w[person organization].include?(k.item_type) ? KnowledgeItem::Stammdaten::NAMEN.to_h { |n| [n, k[n]] } : {}
        )
      end

      # #2755 (cca_builder): Beziehungen einer Person/Organisation — nur in
      # show/create/update, nicht in der Liste (dort wären es N+1 Abfragen).
      # Feldnamen wie beim Schreiben, damit der Agent lesen, ändern und
      # zurückschreiben kann.
      DETAIL_SERIALIZER = ->(k) do
        daten = ITEM_SERIALIZER.call(k)
        return daten unless k.item_type.in?(%w[person organization])
        titel = ->(uuid) { KnowledgeItem.where(uuid: uuid).pick(:title) }
        daten.merge(
          parent_org: k.parent_org_uuid,
          affiliations: k.affiliations_as_person.order(:position).map { |a|
            { org: a.organization_uuid, org_title: titel.(a.organization_uuid), role: a.role.presence,
              from: a.start_at, to: a.end_at, primary: a.primary } },
          members: k.affiliations_as_organization.order(:position).map { |a|
            { person: a.person_uuid, person_title: titel.(a.person_uuid), role: a.role.presence,
              from: a.start_at, to: a.end_at, primary: a.primary } },
          relationships: k.outgoing_relationships.map { |r|
            { to: r.to_uuid, to_title: titel.(r.to_uuid), kind: r.kind, from: r.start_at, until: r.end_at } },
          # #2770: eingehende Beziehungen (nur lesen; geschrieben wird an der
          # Quelle). `inverse_kind` = Gegenrichtung aus dem Katalog, sonst nil.
          incoming_relationships: k.incoming_relationships.ordered.map { |r|
            { from_item: r.from_uuid, from_title: titel.(r.from_uuid), kind: r.kind,
              inverse_kind: Beziehungsarten.gegenrichtung(r.kind), from: r.start_at, until: r.end_at } }
        )
      end

      # #325 (Hans, 2026-05-24): `q` (case-insensitive Title-Substring)
      # + `title` (exakter Match) ergaenzt, damit der Builder-Agent
      # einem Wikilink `[[Title]]` folgen kann ohne Pagination-Bingo.
      def index
        # #708: Kontakt-Assoziationen preloaden — der Serializer liefert sie
        # jetzt mit (sonst N+1 über die Liste).
        scope = lesbar.where(deleted_at: nil)
                  .includes(:postal_addresses, :contact_points, :identifiers, :bank_accounts)
        scope = scope.where(item_type: params[:item_type]) if params[:item_type].present?
        # #2770: Organisationen nach Art bzw. Rechtsform filtern.
        scope = scope.where(org_kind: params[:org_kind].to_s)     if params[:org_kind].present?
        scope = scope.where(legal_form: params[:legal_form].to_s) if params[:legal_form].present?
        if params[:topic_slug].present?
          scope = scope.joins(:topics).where(topics: { slug: params[:topic_slug] })
        end
        if params[:title].present?
          scope = scope.where("LOWER(title) = ?", params[:title].to_s.downcase)
        elsif params[:q].present?
          scope = scope.where("LOWER(title) LIKE ?", "%#{params[:q].to_s.downcase}%")
        end
        render_collection(scope.order(:title), serializer: ITEM_SERIALIZER)
      end

      # #325 (Hans): bei `?include=body` zusaetzlich den Body
      # mitliefern, damit ein Wikilink-Follow ein Request statt zwei
      # ist.
      def show
        item = lesbar.find(params[:uuid])
        payload = DETAIL_SERIALIZER.call(item)
        if params[:include].to_s.include?("body")
          payload[:body] = item.body
        end
        render json: { data: payload }
      end

      def create
        return create_bild if params.key?(:file)
        # #2588: render_mode VOR dem Anlegen prüfen — ein Tippfehler soll kein
        # halbes KI hinterlassen.
        modus = gewuenschter_render_mode
        return render(json: { error: "render_mode must be one of: #{KnowledgeItem.render_modes.keys.join(', ')}",
                              code: "invalid" }, status: :unprocessable_entity) if modus == :ungueltig
        stammdaten = KnowledgeItem::Stammdaten.aus_api(params)   # #2773: vor dem Anlegen prüfen
        beziehungen = beziehungs_args
        Beziehungsarten.pruefen!(params[:item_type], beziehungen[:relationships])   # #2770: ebenso
        item = FileProxy.create(
          actor:     current_actor,
          title:     params.require(:title),
          item_type: params.require(:item_type),
          content:   params.fetch(:content, ""),
          topics:    Array(params[:topics]),
          contacts:  Array(params[:contacts]),
          tags:      Array(params[:tags])
        )
        item.update!(render_mode: modus) if modus
        # #2755: Beziehungen kann FileProxy.create nicht — gleich nachziehen.
        nachtrag = beziehungen.merge(stammdaten.compact_blank)
        FileProxy.update(actor: current_actor, knowledge_item: item, **nachtrag) if nachtrag.any?
        render_one(item.reload, serializer: DETAIL_SERIALIZER, status: :created)
      rescue Beziehungsarten::Unbekannt => e
        render_unbekannte_beziehungsart(e)
      rescue ArgumentError => e
        render json: { error: e.message, code: "invalid" }, status: :unprocessable_entity
      end

      # #2765 (cca_builder): Bild-KI per multipart anlegen — derselbe Weg wie
      # das Einfügen im Editor (paste_image) und ImageToKi: FileProxy.
      # create_with_file mit item_type image, einbettbar per ![[Titel]].
      # Felder: file (image/*), title, optional topics[], item_type (nur
      # "image"). Anders als im Editor wird ein vergebener Titel NICHT still
      # durchnummeriert: Der Agent bettet per Titel ein, ein „(2)" wäre ein
      # stiller Bruch → 409, er wählt selbst.
      def create_bild
        file = params[:file]
        unless file.respond_to?(:content_type) && file.content_type.to_s.start_with?("image/")
          return render(json: { error: "file must be an image upload (multipart, Content-Type image/*)",
                                code: "unsupported_media_type" }, status: :unsupported_media_type)
        end
        if params[:item_type].present? && params[:item_type].to_s != "image"
          return render(json: { error: "with a file upload item_type must be image (or omitted)", code: "invalid" },
                        status: :unprocessable_entity)
        end
        title = params[:title].to_s.strip
        return render(json: { error: "title required", code: "invalid" }, status: :unprocessable_entity) if title.empty?
        if KnowledgeItem.where(deleted_at: nil).by_title_ci(title).exists?
          return render(json: { error: "an item titled \"#{title}\" already exists — choose another title",
                                code: "title_taken" }, status: :conflict)
        end
        item = FileProxy.create_with_file(actor: current_actor, title: title, uploaded_io: file,
                                          item_type: :image, topics: Array(params[:topics]).reject(&:blank?))
        render_one(item.reload, serializer: ITEM_SERIALIZER, status: :created)
      end
      private :create_bild

      # #2872 (cca_builder): mögliche Dubletten unter Personen bzw.
      # Organisationen, Regel aus PersonOrgFinden.treffer. Jede Gruppe mit
      # mindestens zwei Einträgen, die der Agent lesen darf; älteste zuerst
      # (meist das Ziel für merge_into).
      def duplicates
        lesbare = lesbar
        gruppen = PersonOrgFinden.dubletten(params[:item_type].to_s).filter_map do |uuids|
          items = lesbare.where(uuid: uuids, deleted_at: nil).includes(:topics).index_by(&:uuid)
          next if items.size < 2
          { items: uuids.filter_map { |u| items[u] }.map { |k|
              { uuid: k.uuid, title: k.title, aliases: k.aliases, item_type: k.item_type,
                topics: k.topics.map(&:slug), created_at: k.created_at } } }
        end
        render json: { data: gruppen, meta: { total: gruppen.size } }
      rescue PersonOrgFinden::Ungueltig => e
        render json: { error: e.message, code: "invalid" }, status: :unprocessable_entity
      end

      # #2755 (cca_builder): Person/Organisation finden, ins eigene Thema
      # holen oder anlegen — gegen Dubletten. Regel in PersonOrgFinden.
      # Body flach: title, item_type (person|organization), topic (Slug),
      # optional aliases, content (nur beim Anlegen).
      def find_or_create
        thema = Topic.find_by(slug: params[:topic].to_s)
        ergebnis = PersonOrgFinden.new(
          actor: current_actor, title: params[:title], item_type: params[:item_type],
          topic: thema, aliases: Array(params[:aliases]), content: params[:content],
          stammdaten: KnowledgeItem::Stammdaten.aus_api(params).compact_blank   # #2773: nur beim Anlegen
        ).call
        case ergebnis.status
        when :mehrdeutig
          render json: { error: "#{ergebnis.anzahl} existing items match this title or alias; ask a human which one is meant",
                         code: "ambiguous" }, status: :conflict
        else
          status = ergebnis.status == :angelegt ? :created : :ok
          render json: { data: DETAIL_SERIALIZER.call(ergebnis.item.reload),
                         result: { gefunden: "found", uebernommen: "taken_over", angelegt: "created" }[ergebnis.status] },
                 status: status
        end
      rescue PersonOrgFinden::Ungueltig, ArgumentError => e
        render json: { error: e.message, code: "invalid" }, status: :unprocessable_entity
      end

      # #460 (Hans, 2026-06-04): KI-Update via API. Bislang konnte ein
      # rein per Bearer-Token operierender Agent KIs nur ANLEGEN, nie
      # revidieren — das brach „Versionierung statt Überschreibung" und
      # die Pflege-Phase der KI-Erstellung. FLAT-Params, alle optional;
      # nur übergebene Felder werden geändert (Partial-Update). Body geht
      # über FileProxy.update, das Frontmatter und Datei-Spiegel mitzieht.
      def update
        item = KnowledgeItem.find(params[:uuid])
        # #2588: vor jeder Änderung prüfen, sonst bliebe ein halbes Update.
        modus = gewuenschter_render_mode
        raise ArgumentError, "render_mode must be one of: #{KnowledgeItem.render_modes.keys.join(', ')}" if modus == :ungueltig
        stammdaten = KnowledgeItem::Stammdaten.aus_api(params)   # #2773: Katalogfehler vor jeder Änderung
        Beziehungsarten.pruefen!(item.item_type, beziehungs_args[:relationships])   # #2770: ebenso

        # #460: Supersession (Achse B) — superseded_by_uuid setzen/leeren.
        # Erst die Spalte, dann (über FileProxy.update unten) re-exportieren
        # + committen, damit die Ablösung in der git-Historie steht.
        if params.key?(:superseded_by_uuid)
          sb = params[:superseded_by_uuid].to_s.strip
          if sb.empty?
            item.clear_supersession!
          else
            successor = KnowledgeItem.find_by(uuid: sb)
            raise ActiveRecord::RecordNotFound, "successor not found" unless successor
            item.mark_superseded_by!(successor, actor: current_actor)
          end
        end

        args = {}
        args[:title]     = params[:title]           if params.key?(:title)
        args[:content]   = params[:content]         if params.key?(:content)
        args[:item_type] = params[:item_type]       if params.key?(:item_type)
        args[:topics]    = Array(params[:topics])   if params.key?(:topics)
        args[:tags]      = Array(params[:tags])     if params.key?(:tags)
        args[:contacts]  = Array(params[:contacts]) if params.key?(:contacts)
        args[:aliases]   = Array(params[:aliases])  if params.key?(:aliases)
        args.merge!(stammdaten)   # #2773: alle Stammdaten (vorher nur orcid, #516); "" räumt ab
        args.merge!(beziehungs_args)                                          # #2755

        # #708 (Hans): Personen-Kontaktdaten (Adresse/Telefon/IDs) pflegen.
        apply_contact_data!(item)

        # #2588: Darstellung umschalten (wie der <>-Knopf in der Card).
        item.update!(render_mode: modus) if modus

        # Re-Export + Commit, wenn Body/Frontmatter ODER die Supersession
        # sich geändert hat (Letztere ändert das Export-Frontmatter).
        if args.any? || params.key?(:superseded_by_uuid)
          FileProxy.update(actor: current_actor, knowledge_item: item, **args)
        end
        render_one(item.reload, serializer: DETAIL_SERIALIZER)
      rescue Beziehungsarten::Unbekannt => e
        render_unbekannte_beziehungsart(e)
      rescue ArgumentError, ActiveRecord::RecordInvalid => e
        render json: { error: e.message, code: "invalid" }, status: :unprocessable_entity
      end

      # #460 (Hans, 2026-06-04): Soft-Delete via API (Datei wandert in
      # den Papierkorb, deleted_at gesetzt — Restore ist die Inverse im
      # Web). Antwort: das gelöschte Item mit deleted_at.
      def destroy
        item = KnowledgeItem.find(params[:uuid])
        FileProxy.destroy(actor: current_actor, knowledge_item: item)
        render_one(item.reload, serializer: ITEM_SERIALIZER)
      end

      # #516 (Hans, 2026-06-05): Personen-KIs zusammenführen. #1075: vom
      # flachen Autorschafts-Merge auf den vollen EntityMerge umgestellt —
      # alle Daten und Verweise wandern, die Dublette geht in den Papier-
      # korb (statt Supersession). Antwort: das ZIEL (vorher: die Dublette)
      # plus `report` mit den umgezogenen Datensätzen je Kategorie.
      def merge_into
        duplicate = KnowledgeItem.find(params[:uuid])
        target    = KnowledgeItem.find_by(uuid: params.require(:target_uuid).to_s)
        raise ActiveRecord::RecordNotFound, "target not found" unless target
        # #2872: Personen/Organisationen sind gemeinsame Stammdaten — eine
        # Dublette aus einem fremden Thema erst ins Thema des Ziels holen.
        PersonOrgFinden.fuer_zusammenfuehrung_holen(duplicate, target, current_actor)
        report = EntityMerge.merge!(source: duplicate, target: target, actor: current_actor)
        render json: { data: ITEM_SERIALIZER.call(target.reload), report: report }
      rescue EntityMerge::Error => e
        render json: { error: e.message, code: "invalid" }, status: :unprocessable_entity
      end

      def content
        item = KnowledgeItem.find(params[:uuid])
        body = FileProxy.read(actor: current_actor, knowledge_item: item)
        render json: { data: { uuid: item.uuid, content: body } }
      rescue FileProxy::FileNotFound
        render json: { error: "File missing on disk", code: "file_not_found" }, status: :not_found
      end

      # #460 (Hans, 2026-06-04): Edit-Historie (git) eines KI lesen —
      # Achse A der Versionierung, jetzt API-seitig einsehbar.
      def history
        item    = KnowledgeItem.find(params[:uuid])
        commits = KiHistory.for_path(item.file_path, limit: [params.fetch(:limit, 50).to_i, 200].min)
        render json: {
          data: commits.map { |c|
            { sha: c.sha, short_sha: c.short_sha, date: c.date.iso8601,
              author: c.author, subject: c.subject }
          },
          meta: { uuid: item.uuid }
        }
      end

      # Body einer früheren Fassung: GET …/version?sha=<sha>
      def version
        item = KnowledgeItem.find(params[:uuid])
        sha  = params.require(:sha).to_s
        raw  = KiHistory.show(item.file_path, sha)
        if raw.blank?
          render json: { error: "Version leer oder Pfad zur Zeit anders (Rename)", code: "version_empty" },
                 status: :not_found
          return
        end
        _fm, body = MarkdownFrontmatter.parse(raw)
        render json: { data: { uuid: item.uuid, sha: sha, content: body } }
      end

      # Eine alte Fassung wiederherstellen: POST …/restore_version {sha}.
      # Schreibt den damaligen Body via FileProxy.update zurück — ein
      # NEUER Commit, die Historie bleibt vollständig.
      def restore_version
        item = KnowledgeItem.find(params[:uuid])
        sha  = params.require(:sha).to_s
        raw  = KiHistory.show(item.file_path, sha)
        if raw.blank?
          render json: { error: "Version leer — Restore nicht möglich", code: "version_empty" },
                 status: :unprocessable_entity
          return
        end
        fm, body = MarkdownFrontmatter.parse(raw)
        FileProxy.update(actor: current_actor, knowledge_item: item,
                         content: body, title: fm["title"].presence || item.title)
        render_one(item.reload, serializer: ITEM_SERIALIZER)
      end

      # Append-Endpoint für den Chat-Sicherungs-Workflow.
      #
      # Body-Variante 1 — selber Parser wie File-Drop-Importer:
      #   { "content": "<vollständige MD inkl. Frontmatter ODER Light-Header>" }
      #
      # Body-Variante 2 — Felder explizit:
      #   { "content": "<reiner MD-Body>", "title": "...", "source_url": "...", ... }
      #   Importer-Parser bekommt einen synthetisierten Light-Header obendrauf.
      #
      # Match-Hierarchie wie der File-Drop-Importer: append_to → source_url
      # → title → neu. Antwort enthält das (neue oder ergänzte) Item plus
      # `meta.outcome = "created" | "appended"`.
      def append
        raw = params.require(:content).to_s
        raw = inject_overrides_into_light_header(raw, params) if any_override?(params)

        importer = WikiImporter.new(actor: current_actor)
        fm, body = importer.send(:parse, raw)
        target   = importer.send(:lookup_target, fm)

        if target
          session_at = importer.send(:parse_date, fm["created_at"]) ||
                       importer.send(:parse_date, params[:session_at]) ||
                       Date.current
          FileProxy.append_session(
            actor:             current_actor,
            knowledge_item:    target,
            addendum:          body.strip,
            session_at:        session_at,
            frontmatter_merge: { topics: Array(fm["topics"]), tags: Array(fm["tags"]) }
          )
          render json: { data: ITEM_SERIALIZER.call(target.reload),
                         meta: { outcome: "appended" } }
        else
          chat_title = (fm["chat_title"].presence || params[:chat_title]).to_s.strip.presence
          title = (fm["title"].presence || params[:title] || chat_title).to_s.strip
          if title.empty?
            render json: { error: "title required for new item" },
                   status: :unprocessable_entity
            return
          end
          item = FileProxy.create(
            actor:      current_actor,
            title:      title,
            item_type:  :abstract,
            content:    body.strip,
            topics:     Array(fm["topics"]),
            contacts:   [],
            tags:       Array(fm["tags"]).presence || ["chat"]
          )
          # Source-Upsert + Verknüpfung — analog zum WikiImporter, damit
          # source_url/chat_title nicht mehr ans KI hängen.
          importer.send(:link_source!, item, fm)
          render json: { data: ITEM_SERIALIZER.call(item),
                         meta: { outcome: "created" } }, status: :created
        end
      end

      private

      # #2588: nil = nicht übergeben, :ungueltig = unbekannter Wert.
      # #2755: parent_org, affiliations, relationships — Format wie im
      # Frontmatter, das PersonOrgSync liest. Nur gesendete Schlüssel
      # (#1075: fehlender Schlüssel lässt den Bestand stehen); eine Liste
      # ersetzt den Bestand, [] löscht ihn. Bei relationships heißt das
      # Ziel `to` (oder `to_uuid`) und das Ende `until` (oder `to_at`).
      BEZIEHUNGS_FELDER = {
        affiliations:  %i[org role from to primary],
        relationships: %i[to to_uuid kind from until to_at since]
      }.freeze

      def beziehungs_args
        args = {}
        args[:parent_org] = params[:parent_org].to_s if params.key?(:parent_org)
        BEZIEHUNGS_FELDER.each do |feld, erlaubt|
          next unless params.key?(feld)
          eintraege = params[feld]
          raise ArgumentError, "#{feld} must be a list" unless eintraege.nil? || eintraege.is_a?(Array)
          args[feld] = Array(eintraege).map do |e|
            raise ArgumentError, "#{feld} entries must be objects" unless e.respond_to?(:permit)
            e.permit(*erlaubt).to_h.to_hash
          end
        end
        args
      end

      # #2770: Zwischen zwei Organisationen gilt der Katalog — der Agent
      # bekommt die gültigen Bezeichnungen gleich mit.
      def render_unbekannte_beziehungsart(fehler)
        render json: { error: fehler.message, code: "unknown_kind", kind: fehler.bezeichnung,
                       reverse_of: fehler.andere_seite, valid_kinds: fehler.gueltig }.compact,
               status: :unprocessable_entity
      end

      def gewuenschter_render_mode
        return nil unless params.key?(:render_mode)
        wert = params[:render_mode].to_s
        KnowledgeItem.render_modes.key?(wert) ? wert : :ungueltig
      end

      # #708 (Hans): Personen-/Org-Kontaktdaten per API pflegen. Replace-
      # Semantik je Feld (nur wenn der Key gesendet wird): der Agent liest
      # erst die aktuelle Liste (kommt seit #708 in der Serialisierung mit),
      # mergt und schreibt die volle Liste zurück. Pure-DB (#544), kein
      # Frontmatter/Export. Atomar pro Item.
      def apply_contact_data!(item)
        keys = %i[postal_addresses contact_points identifiers].select { |k| params.key?(k) }
        return if keys.empty?

        item.transaction do
          if params.key?(:postal_addresses)
            ersetze_zeilen(item.postal_addresses, Array(params[:postal_addresses]),
                           schluessel: ->(a) { [a[:line1], a[:line2], a[:postal_code], a[:city], a[:country]].map { |v| v.to_s.strip.downcase } },
                           verweis: :recipient_address_id) do |a, i|
              # kind ist Enum (liegenschaft|post); nur setzen wenn angegeben,
              # sonst greift der Default. Ungültige Werte → ArgumentError → 422.
              attrs = { line1: a[:line1], line2: a[:line2], postal_code: a[:postal_code],
                        city: a[:city], country: a[:country],
                        billing: a[:billing].present?, position: i,
                        # #1073: Gueltigkeitszeitraum; fehlt/leer = offene Grenze.
                        valid_from: a[:valid_from].presence, valid_until: a[:valid_until].presence }
              attrs[:kind] = a[:kind] if a[:kind].present?
              attrs
            end
          end
          if params.key?(:contact_points)
            item.contact_points.destroy_all
            Array(params[:contact_points]).each_with_index do |c, i|
              item.contact_points.create!(
                kind: c[:kind], label: c[:label].presence, value: c[:value],
                billing: c[:billing].present?, position: i)
            end
          end
          if params.key?(:identifiers)
            ersetze_zeilen(item.identifiers, Array(params[:identifiers]),
                           schluessel: ->(d) { [d[:label], d[:value]].map { |v| v.to_s.strip.downcase } },
                           verweis: :shown_identifier_ids) do |d, i|
              { label: d[:label], value: d[:value],
                counterparty_uuid: d[:counterparty_uuid].presence, position: i }
            end
          end
        end
      end

      # #1675: Replace-Semantik OHNE „alles löschen, neu anlegen". Rechnungen
      # und Dokumente zeigen per id auf Adressen und Identifier (gewählte
      # Anschrift, gezeigte Identifier). Das alte destroy_all + create! gab bei
      # jedem Lese-Merge-Schreib-Zyklus eines Agenten ALLEN Zeilen neue ids: Die
      # Rechnung hält die Anschrift per Fremdschlüssel fest (→ 500), das
      # Dokument behielt einen Verweis ins Leere. Jetzt: Was inhaltlich gleich
      # bleibt (Schlüssel), behält seine Zeile und wird nur aktualisiert; Neues
      # wird angelegt; was wirklich entfällt, wird gelöscht — und die Verweise
      # darauf vorher ausdrücklich gelöst (der Beleg fällt auf die Automatik
      # zurück) statt tot stehen zu bleiben. Die Web-Oberfläche arbeitet seit
      # #532 aus demselben Grund mit stabilen ids.
      def ersetze_zeilen(bestand, eingang, schluessel:, verweis:)
        frei = bestand.to_a.group_by { |zeile| schluessel.call(zeile.attributes.symbolize_keys) }
        behalten = []
        eingang.each_with_index do |roh, i|
          attrs = yield(roh, i)
          zeile = frei[schluessel.call(roh)]&.shift
          if zeile
            zeile.update!(attrs)
          else
            zeile = bestand.create!(attrs)
          end
          behalten << zeile.id
        end
        entfallen = bestand.where.not(id: behalten)
        verweise_loesen(verweis, entfallen.pluck(:id))
        entfallen.destroy_all
      end

      def verweise_loesen(spalte, ids)
        return if ids.empty?
        [Invoice, Document].each do |modell|
          next unless modell.column_names.include?(spalte.to_s)
          if spalte == :shown_identifier_ids
            modell.unscoped.where("shown_identifier_ids && ARRAY[?]::integer[]", ids).find_each do |beleg|
              beleg.update_columns(shown_identifier_ids: beleg.shown_identifier_ids - ids)
            end
          else
            modell.unscoped.where(spalte => ids).update_all(spalte => nil)
          end
        end
      end

      OVERRIDE_PARAMS = %w[title chat_title source source_url append_to topics tags].freeze

      def any_override?(p)
        OVERRIDE_PARAMS.any? { |k| p[k].present? }
      end

      def inject_overrides_into_light_header(raw, p)
        prefix = OVERRIDE_PARAMS.filter_map do |k|
          v = p[k]
          next if v.blank?
          v = Array(v).join(", ") if k.in?(%w[topics tags]) && v.is_a?(Array)
          # Light-Header-Key: underscores → bindestriche, dann Capitalize
          # je Wortteil ("chat_title" → "Chat-Title").
          key = k.tr("_", "-").split("-").map(&:capitalize).join("-")
          "#{key}: #{v}"
        end.join("\n")
        prefix.empty? ? raw : "#{prefix}\n\n#{raw}"
      end

      # #2872: Personen/Organisationen themenübergreifend für jeden, der in
      # einem Thema schreibt (PersonOrgFinden.lesbar_fuer). Mit on_behalf_of
      # bleibt es bei der strengen Sicht des Anfragenden (#602 S2).
      def lesbar
        return visible(KnowledgeItem) if params[:on_behalf_of].present?
        PersonOrgFinden.lesbar_fuer(current_actor)
      end

      def controller_action_to_capability
        return "read"   if action_name.in?(%w[content history version])
        return "create" if action_name.in?(%w[append find_or_create])
        return "update" if action_name.in?(%w[restore_version merge_into])
        super
      end
    end
  end
end
