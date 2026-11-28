require "open3"

module Inbox
  module Processors
    # Citavi-Workflow (#65): PDF wird in die Inbox hochgeladen; via
    # `Inbox::Bib::Pipeline` werden in Reihenfolge DOI/CrossRef, ISBN/
    # OpenLibrary, eingebettete /Info-Metadaten, AI-Klassifikation und
    # zuletzt der Dateiname probiert. Aus dem ersten erfolgreichen
    # Ergebnis legen wir eine neue `Source` plus ein KI vom Typ
    # `:transcript` mit der PDF-Datei selbst an.
    class PdfBibImport < ProcessorBase
      def self.kind        = "pdf_bib_import"
      def self.label       = "PDF → Source + KI (Citavi)"
      def self.description = "Extrahiert bibliografische Daten (DOI, ISBN, /Info, AI, Filename) und legt Source + PDF-KI an."

      # #2437 (Hans): „Wie kann ich ein PDF per Link importieren?" — gar nicht,
      # bis hierher: Ein Link wurde ein Web-Clip, und der lehnte PDFs ab (#1727).
      # Jetzt nimmt dieser Weg auch einen Link auf ein PDF: process! holt die
      # Datei, legt sie wie einen Upload ab und macht aus dem Eintrag einen
      # pdf_upload. Ab da ist alles derselbe Weg wie beim hochgeladenen PDF —
      # auch ein zweiter Versuch nach einem Fehler lädt nicht noch einmal.
      def self.applies?(item)
        item.source_kind == "pdf_upload" ||
          (item.source_kind == "web_url" && pdf_url?(item.source_url))
      end

      # Erkannt an der Endung im PFAD, ohne Netzaufruf — dieselbe Abwägung wie
      # AudioTranscribe.audio_url? (die Vorschlagsliste läuft je Zeile). Ein
      # PDF hinter einer Adresse ohne .pdf lässt sich im Menü von Hand wählen;
      # process! prüft dann am Inhalt, ob wirklich ein PDF kam.
      # #2544: arXiv-Adressen (pdf/abs, ohne .pdf) gelten ebenfalls als PDF.
      def self.pdf_url?(url)
        return true if Inbox::Bib::Arxiv.arxiv_url?(url)
        URI.parse(url.to_s.strip).path.to_s.downcase.end_with?(".pdf")
      rescue URI::InvalidURIError
        false
      end

      # Behördenbeschlüsse und Studien sind oft größer als die 10 MB, die
      # SafeHttp für Webseiten erlaubt.
      PDF_MAX_BYTES = 50 * 1024 * 1024

      # `pdftotext` als Klassenmethode, damit Tests es bequem stubben
      # können (gleiche Pattern wie Inbox::Yt::YtDlp).
      def self.extract_first_pages(path)
        out, _err, status = Open3.capture3("pdftotext", "-l", "5", path, "-")
        raise "pdftotext (exit #{status.exitstatus}) für #{path}" unless status.success?
        out.to_s
      end

      def process!(item, actor:)
        hole_pdf!(item) if item.source_kind == "web_url"

        path = item.external_path.to_s
        raise "PDF-Pfad fehlt am InboxItem" if path.empty?
        raise "PDF-Datei nicht gefunden: #{path}" unless File.exist?(path)

        text   = self.class.extract_first_pages(path)
        result = Inbox::Bib::Pipeline.call(item: item, path: path, text: text)
        raise "Keine bibliografischen Daten aus DOI/ISBN/PDF-Metadata/AI/Filename ermittelbar." if result.blank?
        # #2437: Kam das PDF über einen Link, ist der Link die Fundstelle.
        result = result.merge(url: item.source_url) if result[:url].blank? && item.source_url.present?

        existing      = Inbox::Bib::SourceMatcher.find(result)
        source        = existing || create_source(result, actor: actor)
        ki            = create_transcript_ki(item, source, actor: actor)

        item.update_column(:result, item.result.merge(
          "source"      => { "slug" => source.slug, "reused" => existing.present? },
          "provenance"  => result[:provenance],
          # #2544: Version, Erst-/Lesefassung, Kategorie — dokumentarisch.
          **(result[:arxiv].present? ? { "arxiv" => result[:arxiv].stringify_keys } : {})
        ))
        record_result(item, knowledge_item: ki)
      end

      private

      # #2437: PDF hinter der Adresse holen und wie einen Upload ablegen.
      # SafeHttp sperrt interne Adressen (auch als Weiterleitungsziel, #1675).
      # Geprüft wird der INHALT, nicht der Content-Type: Manche Server liefern
      # PDFs als application/octet-stream, und eine Fehlerseite mit
      # .pdf-Adresse soll nicht als Dokument im Wissen landen.
      def hole_pdf!(item)
        url = item.source_url.to_s.strip
        raise "InboxItem hat keine source_url" if url.empty?
        # #2544: arxiv.org/abs/… ist die Übersichtsseite — das PDF liegt unter /pdf/….
        url = Inbox::Bib::Arxiv.pdf_url(url) || url

        antwort = SafeHttp.get(url, headers: { "User-Agent" => "miolimOS/1.0 (+pdf-import)" },
                               open_timeout: 5, read_timeout: 60, max_bytes: PDF_MAX_BYTES)
        inhalt = antwort.body.to_s.b
        unless inhalt[0, 1024].include?("%PDF-")
          art = antwort.content_type.to_s.split(";").first.to_s.strip.presence || "unbekannter Inhalt"
          raise "Die Adresse liefert kein PDF (#{art})."
        end

        name = File.basename(URI.parse(antwort.uri.to_s).path.to_s).presence || "dokument.pdf"
        name = "#{name}.pdf" unless name.downcase.end_with?(".pdf")
        ziel = Inbox::UploadAblage.ziel_fuer(name)
        File.binwrite(ziel, inhalt)

        item.update!(source_kind: "pdf_upload", external_path: ziel.to_s,
                     payload: item.payload.merge("original_filename" => name,
                                                 "content_type"      => "application/pdf"))
      rescue SafeHttp::Error => e
        raise e.message
      end

      # Neue Source komplett anlegen — wird NUR aufgerufen, wenn der
      # Matcher keine bestehende gefunden hat. Bestehende Sources
      # werden bewusst nicht überschrieben, weil der User sie händisch
      # gepflegt haben könnte; wir hängen nur ein weiteres KI dran.
      def create_source(result, actor:)
        source = Source.new(slug: build_slug(result))
        source.assign_attributes(
          csl_type:        result[:csl_type].presence || "article-journal",
          title:           result[:title].to_s.strip.presence || "Untitled",
          container_title: result[:container_title].presence,
          publisher:       result[:publisher].presence,
          publisher_place: result[:publisher_place].presence,
          issued_date:     result[:issued_date],
          issued_string:   result[:issued_string].presence,
          volume:          result[:volume].presence,
          issue:           result[:issue].presence,
          pages:           result[:pages].presence,
          abstract:        result[:abstract].presence,
          language:        result[:language].presence,
          archive:          result[:archive].presence,
          archive_location: result[:archive_location].presence,
          url:             result[:url].presence,
          accessed:        Date.current,
          creator:         actor
        )
        source.save!

        Inbox::Bib::SourceMatcher.identifiers(result).each do |ident|
          source.source_identifiers.create!(scheme: ident[:scheme], value: ident[:value])
        end
        sync_creators!(source, result[:authors], actor: actor)
        source
      end

      # Creators nur beim Erstanlegen befüllen — Re-Import soll
      # bestehende Reihenfolge nicht durcheinanderwürfeln.
      def sync_creators!(source, authors, actor:)
        return if source.source_creators.exists?
        Array(authors).each_with_index do |a, idx|
          ki = find_or_create_author(a[:given] || a["given"], a[:family] || a["family"], actor: actor)
          next unless ki
          source.source_creators.create!(knowledge_item_uuid: ki.uuid, role: "author", position: idx)
        end
      end

      def find_or_create_author(given, family, actor:)
        given  = given.to_s.strip
        family = family.to_s.strip
        title  = [given, family].reject(&:blank?).join(" ")
        return nil if title.empty?
        if (existing = KnowledgeItem.persons.by_title_ci(title).first)
          return existing
        end
        ki = FileProxy.create(actor: actor, title: title, item_type: :person, content: "")
        ki.update!(first_name: given.presence, last_name: family.presence)
        ki
      end

      # Citavi-Stil "doe-2024-climate"; bei fehlender Author/Year/Title-
      # Basis fällt's auf Identifier ("doi-…") oder Title-Parameterize zurück.
      def build_slug(result)
        family = Array(result[:authors]).first&.dig(:family).to_s
        family = Array(result[:authors]).first&.dig("family").to_s if family.blank?
        family = family.parameterize
        year   = (result[:issued_date]&.year || result[:issued_string].to_s.scan(/\d{4}/).first).to_s
        title_word = result[:title].to_s
                      .split(/\s+/)
                      .find { |w| w.length > 3 && w !~ /\A(the|der|die|das|and|of|on|in|for|with|als|und|von|une|les)\z/i }
                      .to_s.parameterize
        parts = [family, year, title_word].reject(&:blank?)
        base  =
          if parts.any?                     then parts.join("-")
          elsif result[:identifier].present? then "#{result[:identifier][:scheme].downcase}-#{result[:identifier][:value].to_s.parameterize}"
          else                                  result[:title].to_s.parameterize.presence || "source-#{SecureRandom.hex(3)}"
          end
        slug = base
        i = 2
        while Source.exists?(slug: slug)
          slug = "#{base}-#{i}"
          i += 1
        end
        slug
      end

      def create_transcript_ki(item, source, actor:)
        title = source.title.presence || item.display_title
        File.open(item.external_path, "rb") do |io|
          ki = FileProxy.create_with_file(
            actor:       actor,
            title:       title,
            uploaded_io: io,
            item_type:   :transcript
          )
          ki.update!(bib_source_id: source.id)
          FileProxy.merge_frontmatter!(actor: actor, knowledge_item: ki,
                                        bib_source: source.slug)
          ki.reload
        end
      end
    end
  end
end
