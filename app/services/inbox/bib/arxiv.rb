require "nokogiri"

module Inbox
  module Bib
    # #2544: arXiv-Preprints. Die arXiv-ID kommt aus der Adresse (arxiv.org/pdf
    # oder /abs, auch export.arxiv.org, mit/ohne Version, mit/ohne .pdf),
    # ersatzweise aus dem Stempel am Rand der ersten Seite
    # („arXiv:2606.12683v3 [cs.AI] 10 Nov 2026“). Metadaten liefert die
    # arXiv-Schnittstelle (Atom-XML).
    #
    # Steht VOR DoiCrossref in der Pipeline: Ein Preprint trägt meist keine
    # eigene DOI im Text, aber viele DOIs zitierter Arbeiten — die erste davon
    # hätte CrossRef sonst zur falschen Quelle gemacht.
    module Arxiv
      HOSTS   = %w[arxiv.org www.arxiv.org export.arxiv.org].freeze
      # Neues Schema seit 2007: JJMM.NNNN(N), optional vN.
      ID      = /(\d{4}\.\d{4,5})(v\d+)?/
      PFAD_RE = %r{\A/(?:pdf|abs)/#{ID.source}(?:\.pdf)?/?\z}i
      STEMPEL = /arXiv:\s*#{ID.source}/
      API_URL = "https://export.arxiv.org/api/query?id_list=".freeze
      NS      = { "a" => "http://www.w3.org/2005/Atom", "arxiv" => "http://arxiv.org/schemas/atom" }.freeze
      # Namensteile, die zum Nachnamen gehören („Ludwig van Beethoven“).
      PARTIKEL = %w[van von der den de del della di da du la le dos das ten ter zu].freeze

      # [id, version] aus einer arXiv-Adresse, sonst nil. id ohne Version.
      def self.id_aus_url(url)
        uri = URI.parse(url.to_s.strip)
        return nil unless HOSTS.include?(uri.host.to_s.downcase)
        m = uri.path.to_s.match(PFAD_RE)
        m && [m[1], m[2]]
      rescue URI::InvalidURIError
        nil
      end

      def self.arxiv_url?(url) = !id_aus_url(url).nil?

      # Woher das PDF zu holen ist (abs → pdf; Version bleibt erhalten).
      def self.pdf_url(url)
        id, version = id_aus_url(url)
        id && "https://arxiv.org/pdf/#{id}#{version}"
      end

      def self.id_aus_text(text)
        m = text.to_s.match(STEMPEL)
        m && [m[1], m[2]]
      end

      def self.call(item:, text:, **_)
        id, version = id_aus_url(item&.source_url) || id_aus_text(text)
        return nil if id.blank?
        xml = lookup("#{id}#{version}")
        normalize(xml, id: id)
      end

      def self.lookup(id_mit_version)
        antwort = SafeHttp.get("#{API_URL}#{URI.encode_www_form_component(id_mit_version)}",
                               headers: { "User-Agent" => DoiCrossref::USER_AGENT },
                               open_timeout: 5, read_timeout: 15)
        antwort.body.to_s
      rescue SafeHttp::Error => e
        raise "arXiv-Schnittstelle: #{e.message}"
      end

      # Atom-Antwort → Pipeline-Format. nil, wenn kein passender Eintrag kam
      # (arXiv meldet unbekannte IDs als Eintrag mit Titel „Error“).
      def self.normalize(xml, id:)
        doc   = Nokogiri::XML(xml.to_s)
        entry = doc.at_xpath("//a:entry", NS)
        return nil unless entry
        eintrag_id = text_von(entry, "a:id")
        return nil unless eintrag_id.match?(%r{/abs/#{Regexp.escape(id)}(v\d+)?\z})

        version   = eintrag_id[/#{Regexp.escape(id)}(v\d+)/, 1]
        published = datum(text_von(entry, "a:published"))
        updated   = datum(text_von(entry, "a:updated"))
        kategorie = entry.at_xpath("arxiv:primary_category", NS)&.[]("term").to_s.presence
        {
          provenance:       "arxiv",
          csl_type:         "article",
          title:            text_von(entry, "a:title").squish,
          publisher:        "arXiv",
          archive:          "arXiv",
          archive_location: ["#{id}#{version}", (kategorie && "[#{kategorie}]")].compact.join(" "),
          issued_date:      published,
          abstract:         text_von(entry, "a:summary").squish.presence,
          url:              "https://arxiv.org/abs/#{id}",
          authors:          entry.xpath("a:author/a:name", NS).map { |n| name_teilen(n.text.squish) },
          identifier:       { scheme: "arXiv", value: id },
          identifiers:      [{ scheme: "arXiv", value: id }, { scheme: "DOI", value: "10.48550/arXiv.#{id}" }],
          arxiv:            { id: id, version: version, published: published&.iso8601,
                              updated: updated&.iso8601, kategorie: kategorie }.compact
        }
      end

      # „Tim Genewein“ → given Tim, family Genewein; Partikel gehören zum
      # Nachnamen („Jan van der Berg“ → family „van der Berg“).
      def self.name_teilen(name)
        teile = name.to_s.split(/\s+/)
        return { given: "", family: teile.first.to_s } if teile.size <= 1
        start = teile.size - 1
        start -= 1 while start > 1 && PARTIKEL.include?(teile[start - 1].downcase)
        { given: teile[0...start].join(" "), family: teile[start..].join(" ") }
      end

      def self.text_von(knoten, pfad) = knoten.at_xpath(pfad, NS)&.text.to_s.strip

      def self.datum(wert)
        wert.present? ? Date.parse(wert) : nil
      rescue Date::Error
        nil
      end
    end
  end
end
