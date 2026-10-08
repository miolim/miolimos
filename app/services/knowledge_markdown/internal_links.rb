# #1835 (Hans über immoOS #1834): „Links in Aufgaben-Antworten öffnen im
# Antworten-Bereich („Content missing")."
#
# Der Antworten-Bereich ist ein Turbo-Frame. Ein gewöhnlicher Link auf die
# eigene Anwendung wurde deshalb IN den Frame geladen — Turbo fand dort kein
# passendes Frame-Ziel und schrieb „Content missing"; bei einem Anhang
# passierte gar nichts. ExternalLinks ließ eigene Adressen bewusst in Ruhe
# („damit interne Navigation in Turbo bleibt") — im Frame ist genau das falsch.
#
# Hier bekommt jeder Link auf die eigene Anwendung gesagt, wohin er gehört:
#   • zeigt er auf eine Card, öffnet er sie im Stapel (dieselbe Regel wie ein
#     Wikilink, #1674: Klick ersetzt rechts, Umschalt fragt, Cmd/Strg gehört
#     dem Browser) — ohne Stapel bleibt das href und navigiert normal;
#   • zeigt er auf eine Datei (Anhang, Beleg), öffnet er einen neuen Tab;
#   • sonst navigiert er die ganze Seite (`_top`) statt im Frame zu landen.
class KnowledgeMarkdown
  module InternalLinks
    EIGENER_HOST = ENV.fetch("MIOLIMOS_HOST", "os.miolim.de")

    # Pfad → Stack-Kennung. Die Reihenfolge zählt: Anhänge stehen UNTER
    # /tasks/:id und dürfen nicht als Aufgabe gelesen werden.
    DATEI_PFADE = %r{\A/(?:tasks/\d+/attachments/\d+
                        |task_attachments/
                        |invoices/\d+/(?:pdf|signed_pdf|zugferd_pdf|xrechnung_xml|artifacts/\d+)
                        |documents/\d+/(?:pdf|signed_pdf|artifacts/\d+)
                        |uploads/|files/|rails/active_storage/)}x

    KARTEN_PFADE = [
      [ %r{\A/tasks/(\d+)\z},             ->(id) { "task:#{id}" } ],
      [ %r{\A/knowledge_items/([\w-]+)\z}, ->(id) { id } ],
      [ %r{\A/topics/([\w.-]+)\z},        ->(id) { "topic:#{id}" } ],
      [ %r{\A/awaitings/(\d+)\z},         ->(id) { "awaiting:#{id}" } ],
      [ %r{\A/communications/(\d+)\z},    ->(id) { "communication:#{id}" } ],
      [ %r{\A/documents/(\d+)\z},         ->(id) { "document:#{id}" } ],
      [ %r{\A/invoices/(\d+)\z},          ->(id) { "invoice:#{id}" } ],
      [ %r{\A/inbox/(\d+)\z},             ->(id) { "inboxitem:#{id}" } ],
      [ %r{\A/sources/([\w.-]+)\z},       ->(id) { "src:#{id}" } ],
      [ %r{\A/bank_ledgers/(\d+)\z},      ->(id) { "bankledger:#{id}" } ]
    ].freeze

    module_function

    # Zeigt die Adresse auf die eigene Anwendung? Relative Adressen immer.
    def intern?(href)
      href = href.to_s
      return false if href.blank? || href.start_with?("#", "mailto:", "tel:")
      return true  if href.start_with?("/")

      uri = URI.parse(href)
      uri.host.present? && uri.host == EIGENER_HOST && uri.scheme.to_s.start_with?("http")
    rescue URI::InvalidURIError
      false
    end

    # Die Card hinter der Adresse — oder nil. `?stack=…` gewinnt: Der Link
    # nennt dort selbst die Card-Folge, gemeint ist die letzte (die vorderen
    # sind der Weg dorthin).
    def stack_kennung(href)
      uri = URI.parse(href.to_s)
      aus_stack = CGI.parse(uri.query.to_s)["stack"].first.to_s
                     .split(",").map(&:strip).reject(&:empty?).last
      return aus_stack if aus_stack.present?

      pfad = uri.path.to_s.chomp("/")
      KARTEN_PFADE.each { |muster, bauen| (m = muster.match(pfad)) && (return bauen.call(m[1])) }
      nil
    rescue URI::InvalidURIError
      nil
    end

    def datei?(href)
      pfad = URI.parse(href.to_s).path.to_s
      pfad.match?(DATEI_PFADE) || pfad.match?(/\.(pdf|png|jpe?g|gif|webp|svg|zip|csv|xlsx?|docx?)\z/i)
    rescue URI::InvalidURIError
      false
    end

    def annotate(html)
      doc = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
      geaendert = false
      doc.css("a[href]").each do |a|
        href = a["href"]
        next unless intern?(href)
        # Wikilinks und app-eigene Anker tragen ihr Verhalten schon.
        next if a["data-action"].present? || a["data-controller"].present? || a["target"].present?

        geaendert = true
        if datei?(href)
          a["target"] = "_blank"
          a["rel"]    = "noopener"
        elsif (kennung = stack_kennung(href))
          a["data-action"]      = "click->blade-stack#openInStack"
          a["data-target-uuid"] = kennung
        else
          a["data-turbo-frame"] = "_top"
        end
      end
      geaendert ? doc.to_html.html_safe : html
    end
  end
end
