require "net/http"
require "uri"
require "nokogiri"

module Inbox
  module Processors
    # Minimaler Web-Clipper: lädt die URL, extrahiert title und ein
    # simpel-aufgeräumtes Body-Text, legt KI als web_clip an. Ohne
    # readability-Bibliothek; reicht für die meisten Artikel-Pages.
    class WebClip < ProcessorBase
      # #2544: process! fängt sie und leitet an den PDF-Import um; andere
      # Aufrufer von fetch_html (TED, Kontakte) sehen die klare Meldung.
      class PdfStattHtml < RuntimeError; end

      def self.kind        = "web_clip"
      def self.label       = "Web-Page als KI clippen"
      def self.description = "Lädt die URL, extrahiert Title + Text-Inhalt, legt als web_clip-KI an."

      def self.applies?(item)
        item.source_kind == "web_url" &&
          !YoutubeTranscribe.youtube_url?(item.source_url)
      end

      def process!(item, actor:)
        url = item.source_url.to_s.strip
        raise "InboxItem hat keine source_url" if url.empty?

        begin
          html = fetch_html(url)
        rescue PdfStattHtml
          # #2544: Liefert ein Link ohne .pdf doch ein PDF, übernimmt der
          # PDF-Import (holt die Datei selbst, legt Source + PDF-KI an).
          item.update!(processor_kind: PdfBibImport.kind)
          return PdfBibImport.new.process!(item, actor: actor)
        end
        meta   = extract_meta_tags(html)
        title  = (meta[:title].presence || extract_title(html).presence ||
                  item.title.presence || url)
        body   = extract_article(url, html)

        src = upsert_source(url, title, meta, actor: actor)

        ki = FileProxy.create(
          actor:      actor,
          title:      title,
          item_type:  :transcript,
          content:    body
        )
        if src
          ki.update!(bib_source_id: src.id)
          FileProxy.merge_frontmatter!(actor: actor, knowledge_item: ki,
                                        bib_source: src.slug)
        end
        record_result(item, knowledge_item: ki)
        if @quellen_fehler.present?
          item.update_column(:result, item.result.merge("source_error" => @quellen_fehler))
        end
      end

      # Source als webpage anlegen, Slug aus URL-Hostname + sluggified
      # title. Idempotent über url/title-Kombo. Mit erweiterten Meta-
      # Daten (Author, Description, Site-Name, Published-Date) — siehe
      # #124.
      #
      # #201: Author bekommt zusätzlich eine source_creators-Row (als
      # Person-KI, weil <meta name=author> typischerweise einen
      # Personen-Namen liefert). Bei Mehrdeutigkeit lässt sich das KI
      # später händisch zur Organization umschwenken.
      def upsert_source(url, title, meta, actor:)
        slug = build_slug(url, title)
        return nil if slug.blank?
        s = Source.find_or_initialize_by(slug: slug)
        s.assign_attributes(
          csl_type:        "webpage",
          title:           title,
          publisher:       autorname(meta[:author]),
          container_title: meta[:site_name].presence,
          abstract:        meta[:description].presence,
          issued_string:   meta[:published].presence,
          issued_date:     parse_iso_date(meta[:published]),
          language:        meta[:language].presence,
          url:             url,
          accessed:        Date.current,
          creator:         actor
        )
        s.save!
        Inbox::SourceCreatorLink.link_person!(s, autorname(meta[:author]), actor: actor)
        s
      rescue => e
        # #1471: Der Fehlschlag wird GEMERKT, nicht nur ins Log geschrieben.
        # Vorher blieb hier ein stilles nil: Das Wissenselement entstand ohne
        # Quelle, das Item galt als verarbeitet, und warum keine Quelle da
        # war, stand ausschliesslich in einer Logzeile. Der Clip selbst ist
        # trotzdem etwas wert — deshalb weiter, aber mit Vermerk.
        @quellen_fehler = "#{e.class}: #{e.message}"
        Rails.logger.warn("WebClip: Source-Upsert fehlgeschlagen: #{@quellen_fehler}")
        nil
      end

      # #1471: Manche Seiten tragen als `article:author` eine Profil-Adresse
      # ein (die FAZ ihre Facebook-Seite). Als Autor gespeichert, legt das
      # eine "Person" namens `https://www.facebook.com/faz` an. Eine Adresse
      # ist kein Name.
      def autorname(wert)
        w = wert.to_s.strip
        return nil if w.empty? || w.match?(%r{\A(https?:)?//|\A[a-z][a-z0-9+.-]*:}i)
        w
      end

      def build_slug(url, title)
        host = URI.parse(url).host.to_s.sub(/\Awww\./, "")
        # #1471: `first(40)` schneidet mitten im Wort ab und hinterlaesst dann
        # einen Bindestrich am Ende — den lehnt die Slug-Pruefung der Quelle
        # ab ("lowercase, hyphens, dots, underscores"). Genau daran ist die
        # Quelle zum FAZ-Artikel gescheitert, ohne dass es jemand sah.
        title_slug = title.to_s.parameterize.first(40).sub(/-+\z/, "").sub(/\A-+/, "")
        return nil if host.blank? && title_slug.blank?
        [host.tr(".", "-"), title_slug].reject(&:blank?).join("-")
      end

      private

      # #1675: über SafeHttp — interne Adressen gesperrt (auch als Ziel einer
      # Weiterleitung), Größengrenze, relative Weiterleitungen (#1462) aufgelöst.
      def fetch_html(url, max_redirects: 5)
        antwort = SafeHttp.get(url, headers: { "User-Agent" => "miolimOS/1.0 (+webclip)" },
                               open_timeout: 5, read_timeout: 10, max_redirects: max_redirects)
        # #1727 (Fund neben Hans' Meldung): Zeigt die Adresse auf ein PDF oder
        # ein Bild, kam „invalid byte sequence in UTF-8" aus der Textsuche —
        # eine Fehlermeldung, die nichts sagt. Jetzt sagt sie, was los ist.
        art = antwort.content_type.to_s.split(";").first.to_s.strip
        if art == "application/pdf"
          # #2437/#2544: Den passenden Weg gibt es — process! leitet um.
          raise PdfStattHtml, "Die Adresse liefert ein PDF, keine Webseite — ein Web-Clip braucht HTML. " \
                              "Für PDFs im Menü #{Inbox::Processors::PdfBibImport.label.inspect} wählen."
        elsif art.present? && !art.start_with?("text/", "application/xhtml")
          raise "Die Adresse liefert #{art}, keine Webseite — ein Web-Clip braucht HTML."
        end
        # Ein Server darf trotz text/html kaputte Bytes schicken; `scrub` wirft
        # sie weg, statt später irgendwo mitten im Text zu scheitern.
        antwort.body.force_encoding("UTF-8").scrub("")
      rescue SafeHttp::Error => e
        raise e.message
      end

      def extract_title(html)
        m = html.match(%r{<title[^>]*>(.+?)</title>}im)
        return "" unless m
        decode_entities(m[1].strip.gsub(/\s+/, " "))
      end

      # Sammelt die wichtigsten Meta-Tags aus dem HTML — OpenGraph
      # zuerst (am verlässlichsten), dann Standard-meta + JSON-LD-
      # Fallbacks. Reicht für 90 % der Artikel-Pages, ohne Readability-
      # Bibliothek. (#124)
      def extract_meta_tags(html)
        {
          title:       meta_value(html, %w[og:title twitter:title]),
          author:      meta_value(html, %w[author article:author og:author twitter:creator]),
          description: meta_value(html, %w[og:description description twitter:description]),
          site_name:   meta_value(html, %w[og:site_name application-name]),
          published:   meta_value(html, %w[article:published_time og:published_time
                                            citation_publication_date date dc.date pubdate]),
          language:    extract_lang_attr(html)
        }
      end

      # Schaut der Reihe nach in <meta name="…"> und <meta property="…">
      # nach den gegebenen Keys; liefert den ersten nicht-leeren content.
      def meta_value(html, keys)
        keys.each do |key|
          esc = Regexp.escape(key)
          m = html.match(%r{<meta\s+(?:name|property)=["']#{esc}["']\s+content=["']([^"']+)["']}im) ||
              html.match(%r{<meta\s+content=["']([^"']+)["']\s+(?:name|property)=["']#{esc}["']}im)
          return decode_entities(m[1].strip) if m && !m[1].strip.empty?
        end
        nil
      end

      def extract_lang_attr(html)
        m = html.match(%r{<html\s+[^>]*lang=["']([a-zA-Z-]+)["']}im)
        m && m[1].downcase
      end

      def parse_iso_date(s)
        return nil if s.blank?
        Date.parse(s.to_s) rescue nil
      end

      # #693 (Hans): Readability-lite via Nokogiri statt roher Tag-Strip.
      # Vorher landete die GANZE Seite (Navigation, Footer, Cookie-Banner,
      # Player-Bedienelemente) im Body. Jetzt: Boilerplate-Container
      # entfernen, den Hauptinhalt bevorzugen (<article> mit dem meisten
      # Text, sonst <main>, sonst <body>) und nur Inhalts-Blöcke (p/h/li/
      # blockquote) als Text ziehen. (Paywall bleibt unlösbar — bei
      # zahlungspflichtigen Artikeln kommt nur die öffentliche Vorschau.)
      # #1471 (Hans): „Die Inhalte unter diesen Zwischenüberschriften fehlen."
      #
      # Nicht jede Seite setzt Absätze als <p>. Die FAZ schreibt sie als
      # `div.p1` — die drei Abschnitte „Die Datenbremse", „Die Energiebremse"
      # und „Der Kapitalbedarf" standen so im Artikel und fielen komplett
      # heraus (2.980 Zeichen). Die fett gesetzten Zwischenüberschriften kamen
      # durch, weil sie <strong> sind; der Text darunter nicht. Genau das hat
      # den Artikel zerpflückt aussehen lassen.
      #
      # Aufgenommen wird deshalb ein <div>, wenn es sich wie ein Absatz
      # verhält: genug eigener Text, KEINE weiteren Blöcke darin (sonst nähme
      # man den Wrapper und seinen Inhalt doppelt), und nicht überwiegend
      # Verweistext — daran erkennt man die „Mehr zum Thema"-Kästen, die
      # sonst mitten im Text landen. Gemessen an Hans' Artikel: Fließtext
      # 0,00 Verweisanteil, der Teaser-Kasten 0,94.
      ABSATZ_DIV_MIN   = 120
      ABSATZ_DIV_LINKS = 0.5

      # #1485: Leserkommentare gehoeren nicht zum Artikel. Bewusst eng
      # gehalten — es sind die Bezeichner, die WordPress (und Disqus)
      # vergeben, kein Freitext-Treffer auf „comment". Ein Wort wie
      # „commentary" im Klassennamen soll den Artikel nicht kosten.
      KOMMENTARE = "article.comment-body, #comments, #respond, #disqus_thread, " \
                   ".comments-area, .comment-list, .comment-respond, " \
                   "[id^=comment-], [id^=div-comment-]".freeze

      # Anteil des Seitentextes, den ein Kandidat mindestens tragen muss, um
      # als Artikel durchzugehen. Herleitung siehe extract_body.
      ARTIKEL_MIN_ANTEIL = 0.25

      # #1485: Wo kein <article> den Beitrag markiert, tun es oft benannte
      # Inhalts-Container. Bewusst nur EINDEUTIGE Namen: `articleBody` ist
      # Microdata-Standard, `entry-content` die WordPress-Konvention,
      # `theme-post-content` der Elementor-Baustein.
      #
      # Das breitere `post-content` stand hier zwischendurch und ist wieder
      # raus: Auf Substack (Clip #21) traf es einen Container, der die
      # Dachzeile mitsamt Untertitel („Inside a marketing org with no
      # marketers, just 40 AI agents") ausschliesst — 512 Zeichen weniger,
      # darunter echter Inhalt. Ein Container, der den Anfang abschneidet,
      # ist schlimmer als etwas Seiten-Beiwerk am Ende.
      INHALTS_CONTAINER = "[itemprop=articleBody], [class*=entry-content], " \
                          "[class*=theme-post-content], [class*=article-body], " \
                          "[class*=articleBody]".freeze

      # Die engste Wurzel, die den Beitrag noch ganz enthaelt: erst <article>,
      # dann ein Inhalts-Container, sonst nichts (dann greift main/body).
      # Beide muessen plausibel sein — siehe pruefe_anteil.
      def inhalts_wurzel(doc)
        pruefe_anteil(doc, doc.css("article").max_by { |a| a.text.to_s.strip.length }) ||
          pruefe_anteil(doc, doc.css(INHALTS_CONTAINER).max_by { |n| n.text.to_s.strip.length })
      end

      # Ein Kandidat gilt nur, wenn er einen nennenswerten Anteil des
      # Seitentextes traegt. `nil` heisst: Das Merkmal markiert hier etwas
      # anderes als den Beitrag.
      def pruefe_anteil(doc, kandidat)
        return nil unless kandidat

        rumpf  = doc.at_css("main") || doc.at_css("body") || doc
        gesamt = rumpf.text.to_s.strip.length
        return kandidat if gesamt.zero?

        (kandidat.text.to_s.strip.length.to_f / gesamt) >= ARTIKEL_MIN_ANTEIL ? kandidat : nil
      end

      def absatz_div?(node)
        text = node.text.to_s.strip
        return false if text.length < ABSATZ_DIV_MIN
        return false if node.css("p, h1, h2, h3, h4, h5, h6, li, blockquote, div")
                            .any? { |k| k.text.to_s.strip.length >= ABSATZ_DIV_MIN }

        verweise = node.css("a").sum { |a| a.text.to_s.strip.length }
        (verweise.to_f / text.length) < ABSATZ_DIV_LINKS
      end

      def extract_body(html, base_url = nil)
        doc = Nokogiri::HTML(html)
        # NUR klare Boilerplate-Container entfernen. <header>/<figcaption>
        # bleiben drin — dort steht oft der Standfirst/Untertitel (Inhalt);
        # die Seiten-Chrome hält die <article>-Präferenz unten ohnehin raus.
        # `footer` steht bewusst NICHT in dieser Liste — siehe unten: Die
        # Fusszeile INNERHALB eines <article> traegt oft den Autoren-Kasten,
        # und den will man haben. Seiten-Fusszeilen fliegen gleich danach raus.
        doc.css(
          "script, style, noscript, nav, aside, form, svg, " \
          "button, iframe, [role=navigation], [role=banner], " \
          "[role=contentinfo], [aria-hidden=true]"
        ).remove
        # #693 (Hans): Social-/Teilen-Listen leaken sonst ans Artikelende
        # (z.B. „Facebook Messenger", „E-Mail"). Klassen-basiert raus (CSS
        # ohne i-Flag — Nokogiri kennt es nicht; Klassen sind lowercase).
        doc.css("[class*=share], [class*=Share], [class*=social], " \
                "[class*=Social], [class*=teilen], [data-ct-area*=sharing]").remove
        # #1485: Leserkommentare sind nicht der Artikel — siehe KOMMENTARE.
        doc.css(KOMMENTARE).remove

        # #1485 (Hans): „Hier wurde wieder der Volltext nicht erkannt."
        #
        # Die Regel „nimm das <article> mit dem meisten Text" unterstellt,
        # dass <article> den Artikel meint. Auf WordPress-Seiten stimmt das
        # nicht: Dort ist JEDER Leserkommentar ein <article> (formal richtig
        # — die Norm meint mit <article> ein in sich geschlossenes Stueck
        # Inhalt, nicht den Hauptinhalt), und der Beitrag selbst steckt in
        # divs. Bei worldbeyondwar.org gab es sieben <article>: fuenf
        # Kommentare und zwei Teaser-Kacheln. Uebernommen wurde der laengste
        # Kommentar (454 Zeichen) statt des Briefes (8.562).
        #
        # Zwei Schnitte, die zusammen wirken. Die Kommentare sind oben schon
        # raus — das allein reicht aber nicht, dann bliebe die 32 Zeichen
        # lange Teaser-Kachel als Wurzel. Deshalb muss ein <article> auch
        # plausibel sein: Es traegt einen nennenswerten Anteil des
        # Seitentextes, sonst wird es verworfen.
        #
        # Der Schwellwert ist an den bisherigen 14 Clips gemessen, nicht
        # geraten: Der niedrigste Anteil eines ECHTEN Artikels lag bei 0,56
        # (faz.net hinter der Bezahlschranke), der Kommentar bei 0,04.
        # Dazwischen ist viel Platz; 0,25 liegt weit von beiden Seiten weg.
        #
        # Bleibt kein <article> uebrig, wird nicht sofort die ganze Seite
        # genommen: Erst kommen die ueblichen Inhalts-Container dran
        # (INHALTS_CONTAINER). Sonst haengen an einem sauber erkannten Text
        # noch „Related Articles", Spendenkasten und Sprachauswahl.
        artikel_root = inhalts_wurzel(doc)
        root = artikel_root || doc.at_css("main") || doc.at_css("body") || doc

        # #1471 (Hans): „Wenn man den Autorenkasten zuverlaessig erkennen
        # kann, kann er mitkommen." — Kann man, und zwar an zwei Merkmalen
        # zusammen: Er steht in einer Fusszeile INNERHALB des Artikels (die
        # HTML-Norm sieht `footer` im `article` genau dafuer vor: Autor,
        # Datum, Schlagworte), und er liest sich wie ein Absatz.
        #
        # Die Fusszeile der SEITE fliegt weiter raus. Und ohne erkannten
        # Artikel bleibt es beim alten Verhalten — dort waere `root` die
        # ganze Seite, und die Seiten-Fusszeile kaeme mit herein.
        doc.css("footer").each do |f|
          f.remove unless artikel_root && (f == root || f.ancestors.include?(root))
        end

        # #736 (Hans): Interview-Fragen stehen bei manchen Seiten (z.B.
        # FAZ) als block-eigenstaendige <strong>/<b> NEBEN den Antwort-
        # <p> — nicht in p/h/li/blockquote. Vorher fielen sie raus und das
        # Interview wurde zur fragenlosen Antwort-Wueste. Loesung: solche
        # standalone <strong>/<b> als Inhaltsbloecke mitnehmen — aber NUR,
        # wenn sie nicht in einem Block stecken (inline-Fett im Absatz waere
        # sonst doppelt). css() liefert die Knoten in Dokumentreihenfolge,
        # Frage und Antwort bleiben also korrekt verzahnt.
        inline_tags = %w[strong b]
        block_tags  = %w[p h1 h2 h3 h4 h5 h6 li blockquote]
        blocks = root.css("p, h1, h2, h3, h4, h5, h6, li, blockquote, strong, b, div").reject do |b|
          if b.ancestors.any? { |a| a.name == "footer" }
            # #1471: In einer Artikel-Fusszeile steht BEIDES — der
            # Autoren-Kasten und die "Mehr zum Thema"-Teaser. Gemessen an
            # faz.net kamen die Teaser als Ueberschriften herein, die den
            # Absatz-Test gar nicht durchlaufen. Deshalb gilt er hier fuer
            # JEDEN Block: genug eigener Text, nicht ueberwiegend Verweise.
            # Der Autoren-Kasten (489 Zeichen Prosa) besteht ihn, eine
            # Teaser-Zeile nicht.
            !absatz_div?(b)
          elsif inline_tags.include?(b.name)
            # #1471: Auch ein Absatz-<div> zaehlt jetzt als Block. Sonst kaeme
            # die fett gesetzte Zwischenueberschrift zweimal — einmal aus der
            # #736-Regel und einmal im Text des Absatzes, in dem sie steht.
            b.ancestors.any? { |a| block_tags.include?(a.name) || (a.name == "div" && absatz_div?(a)) }
          elsif b.name == "div"
            !absatz_div?(b)
          else
            false
          end
        end
        # #693 (Hans): Boilerplate-Zeilen filtern. #758: der Filter prüft den
        # REINEN Text des Blocks — die Markdown-Marker (`#`, `**`, `>`) würden
        # die Exakt-Vergleiche der Share-Labels sonst brechen.
        share_labels = ["facebook", "facebook messenger", "messenger", "twitter",
                        "x", "whatsapp", "telegram", "e-mail", "email", "teilen",
                        "drucken", "merken", "link kopieren", "kommentieren",
                        "pocket", "linkedin", "xing", "flipboard"]
        # #693 (Hans): Z+/Freebie-Schenk-Banner ist kein Artikelinhalt.
        gift_re = /schenken sie diesen z|diesen monat können sie noch|artikel verschenken|sie haben diesen z\+|jemandem ohne abo/i
        boilerplate = lambda do |plain|
          dl = plain.downcase
          plain.length < 2 ||
            share_labels.include?(dl) ||
            dl.match?(/\A(jetzt )?(teilen|drucken|merken)( auf)?:?\z/) ||
            plain.match?(gift_re)
        end

        # #758 (Hans, 2026-06-22): Auszeichnungen MITNEHMEN — jeden Inhalts-
        # block zu Markdown wandeln (Überschriften → #, Fett → **, Kursiv → *,
        # Listen → -, Zitate → >, Links → []()) statt nur `.text` zu ziehen.
        if blocks.any?
          blocks.filter_map { |node|
            next if boilerplate.call(node.text.to_s.strip.gsub(/\s+/, " "))
            block_to_markdown(node, base_url).strip.presence
          }.join("\n\n")
        else
          root.text.to_s.split("\n").map(&:strip).reject { |l| boilerplate.call(l) }.join("\n\n")
        end
      end

      # #758 (Hans, 2026-06-22): Einen Inhaltsblock-Knoten in eine Markdown-
      # Zeile wandeln. Überschriften/Listen/Zitate bekommen ihr Präfix, der
      # Rest (Absatz, standalone-Fett aus #736) übernimmt nur die Inline-
      # Auszeichnung.
      def block_to_markdown(node, base_url = nil)
        inner = inline_markdown(node, base_url).strip
        return "" if inner.empty?
        case node.name
        when /\Ah([1-6])\z/
          ("#" * Regexp.last_match(1).to_i) + " " + inner
        when "li"
          "- " + inner
        when "blockquote"
          inner.split("\n").map { |l| "> #{l}".rstrip }.join("\n")
        when "strong", "b"
          "**#{inner}**"
        else
          inner
        end
      end

      # Wandelt die Kind-Knoten eines Elements in Inline-Markdown. Fett/Kursiv/
      # Code/Links werden ausgezeichnet; führende/abschließende Leerzeichen
      # bleiben AUSSERHALB der Marker (sonst ungültiges Markdown, z.B. `** x **`).
      def inline_markdown(node, base_url = nil)
        node.children.map { |c| inline_node(c, base_url) }.join
      end

      def inline_node(node, base_url = nil)
        return node.text.gsub(/\s+/, " ") if node.text?
        return "" unless node.element?

        inner = inline_markdown(node, base_url)
        lead  = inner[/\A\s*/]
        trail = inner[/\s*\z/]
        core  = inner.strip

        case node.name
        when "strong", "b"
          core.empty? ? inner : "#{lead}**#{core}**#{trail}"
        when "em", "i"
          core.empty? ? inner : "#{lead}*#{core}*#{trail}"
        when "code"
          core.empty? ? inner : "#{lead}`#{core}`#{trail}"
        when "a"
          href = absolutize(node["href"].to_s.split("#").first, base_url) || node["href"].to_s
          (core.empty? || href.blank?) ? inner : "#{lead}[#{core}](#{href})#{trail}"
        when "br"
          " "
        else
          inner
        end
      end

      # #693 (Hans): Viele Artikel sind über mehrere HTML-Seiten verteilt
      # (Zeit.de: „Seite 1/6"). Ein anonymer/Freebie-Abruf der Artikel-URL
      # liefert dann nur Seite 1. Lösung: die „Auf einer Seite"-/Komplett-
      # ansicht-Version bevorzugen (eine Anfrage, ganzer Artikel); fehlt
      # die, den Pagination-Seiten (…/seite-N) folgen und die Bodies
      # zusammenfügen. Die Query der Ausgangs-URL (z.B. ?freebie=…) wird auf
      # die Folge-URLs übernommen, damit die Paywall auch dort offen bleibt.
      def extract_article(url, html)
        doc       = Nokogiri::HTML(html)
        base_body = extract_body(html, url)

        single = single_page_url(doc, url)
        if single
          begin
            full = extract_body(fetch_html(single), single)
            return full if full.length > base_body.length
          rescue => e
            Rails.logger.warn("WebClip: Komplettansicht #{single} fehlgeschlagen: #{e.class} #{e.message}")
          end
        end

        pages = pagination_urls(doc, url)
        if pages.any?
          bodies = [base_body]
          pages.each do |purl|
            begin
              bodies << extract_body(fetch_html(purl), purl)
            rescue => e
              Rails.logger.warn("WebClip: Subseite #{purl} fehlgeschlagen: #{e.class} #{e.message}")
            end
          end
          joined = bodies.reject(&:blank?).join("\n\n")
          return joined if joined.length > base_body.length
        end

        base_body
      end

      # „Auf einer Seite lesen"/Komplettansicht-Link: erster Treffer (href
      # enthält „komplettansicht" ODER Linktext „Auf einer Seite"), absolut
      # gemacht, Fragment gestreift, Query der Ausgangs-URL geerbt. Nil,
      # wenn es dieselbe Seite wäre.
      def single_page_url(doc, base_url)
        link = doc.css("a[href]").find do |a|
          a["href"].to_s.match?(/komplettansicht/i) ||
            a.text.to_s.strip.match?(/\Aauf einer seite\b/i)
        end
        return nil unless link
        target = absolutize(link["href"].to_s.split("#").first, base_url)
        return nil if target.blank? || same_page?(target, base_url)
        inherit_query(target, base_url)
      end

      # Pagination-Seiten (…/seite-N oder ?seite=/?page=N), dedupliziert in
      # Dokumentreihenfolge, ohne die aktuelle (erste) Seite.
      def pagination_urls(doc, base_url)
        seen = {}
        doc.css("a[href]").each do |a|
          href = absolutize(a["href"].to_s.split("#").first, base_url)
          next if href.blank?
          next unless href.match?(%r{/seite-\d+\b}i) || href.match?(/[?&](seite|page)=\d+\b/i)
          next if same_page?(href, base_url)
          seen[href] ||= inherit_query(href, base_url)
        end
        seen.values
      end

      def absolutize(href, base_url)
        return nil if href.blank?
        URI.join(base_url, href).to_s
      rescue StandardError
        nil
      end

      # Query (z.B. freebie-Token) der Ausgangs-URL übernehmen, falls die
      # Ziel-URL selbst keine hat.
      def inherit_query(target, base_url)
        q = (URI.parse(base_url).query rescue nil)
        return target if q.blank?
        u = URI.parse(target)
        u.query = q if u.query.blank?
        u.to_s
      rescue StandardError
        target
      end

      def same_page?(a, b)
        ua = URI.parse(a)
        ub = URI.parse(b)
        ua.host == ub.host && ua.path.to_s.chomp("/") == ub.path.to_s.chomp("/")
      rescue StandardError
        false
      end

      def decode_entities(s)
        s.gsub("&amp;", "&").gsub("&lt;", "<").gsub("&gt;", ">")
         .gsub("&quot;", '"').gsub("&#39;", "'").gsub("&nbsp;", " ")
         .gsub(/&#(\d+);/) { [Regexp.last_match(1).to_i].pack("U") }
      end
    end
  end
end
