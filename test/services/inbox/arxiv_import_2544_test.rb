require "test_helper"

# #2544: arXiv-Links (pdf/abs, mit/ohne Version, export.arxiv.org) werden als
# Source + PDF-KI importiert; Metadaten aus der arXiv-Schnittstelle (gestubbt).
class ArxivImport2544Test < ActiveSupport::TestCase
  ATOM = <<~XML.freeze
    <?xml version="1.0" encoding="UTF-8"?>
    <feed xmlns="http://www.w3.org/2005/Atom" xmlns:arxiv="http://arxiv.org/schemas/atom">
      <title>arXiv Query: id_list=2606.12683</title>
      <entry>
        <id>http://arxiv.org/abs/2606.12683v3</id>
        <updated>2026-11-10T12:00:00Z</updated>
        <published>2026-06-15T17:59:59Z</published>
        <title>From AGI to ASI:
          A Roadmap</title>
        <summary>  We discuss
          the path.  </summary>
        <author><name>Tim Genewein</name></author>
        <author><name>Jan van der Berg</name></author>
        <author><name>Shane Legg</name></author>
        <arxiv:primary_category term="cs.AI" scheme="http://arxiv.org/schemas/atom"/>
      </entry>
    </feed>
  XML

  FEHLER = <<~XML.freeze
    <?xml version="1.0" encoding="UTF-8"?>
    <feed xmlns="http://www.w3.org/2005/Atom">
      <entry><id>http://arxiv.org/api/errors#incorrect_id_format_for_9999.99999</id><title>Error</title></entry>
    </feed>
  XML

  A = Inbox::Bib::Arxiv

  setup do
    @hans = create_human
    grant(@hans, "KnowledgeItem", %w[read create update delete])
    grant(@hans, "Source",        %w[read create update delete])
    @abrufe = []
  end

  # ── Erkennung ────────────────────────────────────────────────────────────
  test "erkennt pdf- und abs-Adressen, mit und ohne Version und .pdf, auch export.arxiv.org" do
    {
      "https://arxiv.org/pdf/2606.12683"            => ["2606.12683", nil],
      "https://arxiv.org/pdf/2606.12683v3"          => ["2606.12683", "v3"],
      "https://arxiv.org/pdf/2606.12683v3.pdf"      => ["2606.12683", "v3"],
      "http://www.arxiv.org/abs/2606.12683"         => ["2606.12683", nil],
      "https://export.arxiv.org/abs/2606.12683v2/"  => ["2606.12683", "v2"],
      "https://arxiv.org/pdf/0704.0001"             => ["0704.0001", nil]
    }.each { |url, erwartet| assert_equal erwartet, A.id_aus_url(url), url }

    ["https://example.org/pdf/2606.12683", "https://arxiv.org/list/cs.AI/recent",
     "https://arxiv.org/abs/kaputt", "nicht mal eine adresse"].each do |url|
      assert_nil A.id_aus_url(url), url
    end
  end

  test "arXiv-Links schlagen den PDF-Import vor und gelten für ihn" do
    %w[https://arxiv.org/pdf/2606.12683 https://arxiv.org/abs/2606.12683].each do |url|
      item = InboxItem.new(source_kind: "web_url", source_url: url)
      assert_equal "pdf_bib_import", item.suggested_processor_kind, url
      assert Inbox::Processors::PdfBibImport.applies?(item), url
    end
  end

  test "abs wird zur pdf-Adresse, die Version bleibt" do
    assert_equal "https://arxiv.org/pdf/2606.12683v3", A.pdf_url("https://arxiv.org/abs/2606.12683v3")
    assert_equal "https://arxiv.org/pdf/2606.12683",   A.pdf_url("https://export.arxiv.org/abs/2606.12683")
    assert_nil A.pdf_url("https://example.org/x.pdf")
  end

  test "ID ersatzweise aus dem Stempel der ersten Seite" do
    assert_equal ["2606.12683", "v3"], A.id_aus_text("foo\narXiv:2606.12683v3 [cs.AI] 10 Nov 2026\nbar")
    assert_nil A.id_aus_text("kein Stempel")
  end

  # ── Pipeline-Stufe ───────────────────────────────────────────────────────
  test "normalize übernimmt Titel, Autoren in Reihenfolge, Daten, Version, Kategorie, Kennungen" do
    r = A.normalize(ATOM, id: "2606.12683")
    assert_equal "From AGI to ASI: A Roadmap", r[:title]
    assert_equal "article", r[:csl_type]
    assert_equal "arXiv", r[:publisher]
    assert_equal Date.new(2026, 6, 15), r[:issued_date], "Datum der Erstfassung"
    assert_equal "We discuss the path.", r[:abstract]
    assert_equal "https://arxiv.org/abs/2606.12683", r[:url]
    assert_equal "2606.12683v3 [cs.AI]", r[:archive_location]
    assert_equal [{ given: "Tim", family: "Genewein" }, { given: "Jan", family: "van der Berg" },
                  { given: "Shane", family: "Legg" }], r[:authors]
    assert_equal [{ scheme: "arXiv", value: "2606.12683" }, { scheme: "DOI", value: "10.48550/arXiv.2606.12683" }],
                 r[:identifiers]
    assert_equal({ id: "2606.12683", version: "v3", published: "2026-06-15", updated: "2026-11-10", kategorie: "cs.AI" },
                 r[:arxiv])
  end

  test "unbekannte ID (Fehlereintrag) ergibt nil, die Pipeline macht weiter" do
    assert_nil A.normalize(FEHLER, id: "9999.99999")
    assert_nil A.normalize("", id: "2606.12683")
  end

  test "Pipeline: arXiv kommt vor CrossRef; ohne Antwort geht es mit den alten Stufen weiter" do
    assert_equal Inbox::Bib::Arxiv, Inbox::Bib::Pipeline.strategies.first
    item = InboxItem.new(source_kind: "pdf_upload", source_url: "https://arxiv.org/pdf/2606.12683")
    ersatz = { title: "Aus /Info", authors: [] }
    mit_strategie_stub(Inbox::Bib::DoiCrossref, nil) do
      mit_strategie_stub(Inbox::Bib::IsbnOpenlibrary, nil) do
        mit_strategie_stub(Inbox::Bib::EmbeddedInfo, ersatz) do
          ersetze(A, :lookup, ->(_) { raise "arXiv-Schnittstelle: Zeitüberschreitung" }) do
            r = Inbox::Bib::Pipeline.call(item: item, path: "/x.pdf", text: "")
            assert_equal "Aus /Info", r[:title]
          end
        end
      end
    end
  end

  # ── Ganzer Weg ───────────────────────────────────────────────────────────
  test "pdf- und abs-Link ergeben dieselbe Source mit Kennungen; der zweite Import findet sie wieder" do
    with_isolated_miolimos_base do
      Dir.mktmpdir do |dir|
        mit_ablage(dir) do
          mit_arxiv do
            erster  = importiere("https://arxiv.org/pdf/2606.12683")
            zweiter = importiere("https://arxiv.org/abs/2606.12683")

            assert_includes @abrufe, "https://arxiv.org/pdf/2606.12683"
            refute @abrufe.any? { |u| u.include?("/abs/") }, "abs wird nicht als PDF geholt: #{@abrufe}"

            source = Source.find_by!(slug: erster.result.dig("source", "slug"))
            assert_equal "From AGI to ASI: A Roadmap", source.title
            assert_equal "article", source.csl_type
            assert_equal "arXiv", source.publisher
            assert_equal 2026, source.issued_date.year
            assert_equal "https://arxiv.org/abs/2606.12683", source.url
            assert_match(/\Agenewein-2026-/, source.slug)
            assert_equal({ "arXiv" => "2606.12683", "DOI" => "10.48550/arXiv.2606.12683" },
                         source.source_identifiers.to_h { |i| [i.scheme, i.value] })
            assert_equal %w[Genewein van\ der\ Berg Legg],
                         source.source_creators.order(:position).map { |c| c.knowledge_item.last_name }
            assert_equal "v3", erster.result.dig("arxiv", "version")

            assert_equal source.slug, zweiter.result.dig("source", "slug")
            assert zweiter.result.dig("source", "reused"), "zweiter Import legt keine neue Source an"
            assert_equal 1, Source.joins(:source_identifiers).where(source_identifiers: { scheme: "arXiv" }).count
            [erster, zweiter].each do |item|
              ki = KnowledgeItem.find_by!(uuid: item.result["created"].first["uuid"])
              assert_equal "transcript", ki.item_type
              assert_equal source.id, ki.bib_source_id
            end
          end
        end
      end
    end
  end

  test "Web-Clip leitet einen Link ohne .pdf, der ein PDF liefert, an den PDF-Import weiter" do
    with_isolated_miolimos_base do
      Dir.mktmpdir do |dir|
        item = InboxItem.create!(creator: @hans, source_kind: "web_url", status: "pending",
                                 source_url: "https://example.org/download?id=7")
        pdf = SafeHttp::Antwort.new(body: (+"%PDF-1.7 stub").b, uri: URI.parse(item.source_url),
                                    content_type: "application/pdf")
        mit_ablage(dir) do
          ersetze(SafeHttp, :get, ->(*, **) { pdf }) do
            ersetze(Inbox::Processors::PdfBibImport, :extract_first_pages, "x") do
              ersetze(Inbox::Bib::Pipeline, :call, { title: "Bericht", csl_type: "report", authors: [] }) do
                Current.set(actor: @hans) { Inbox::Processors::WebClip.run(item, actor: @hans) }
              end
            end
          end
        end
        item.reload
        assert_equal "processed", item.status, item.error_message
        assert_equal "pdf_bib_import", item.processor_kind
        assert_equal "pdf_upload", item.source_kind
        assert_equal "Bericht", Source.find_by!(slug: item.result.dig("source", "slug")).title
      end
    end
  end

  private

  # Minitest 6 hat kein `stub` mehr: Methode auf Zeit ersetzen. `wert` ist ein
  # Lambda (wird aufgerufen) oder ein fester Rückgabewert.
  def ersetze(ziel, name, wert)
    alt = ziel.method(name)
    ziel.define_singleton_method(name) { |*a, **k| wert.respond_to?(:call) ? wert.call(*a, **k) : wert }
    yield
  ensure
    ziel.define_singleton_method(name, alt)
  end

  def importiere(url)
    item = InboxItem.create!(creator: @hans, source_kind: "web_url", status: "pending", source_url: url)
    ersetze(Inbox::Processors::PdfBibImport, :extract_first_pages, "") do
      Current.set(actor: @hans) { Inbox::Processors::PdfBibImport.run(item, actor: @hans) }
    end
    item.reload
    assert_equal "processed", item.status, item.error_message
    item
  end

  # PDF-Abruf und arXiv-Schnittstelle in einem Stub; merkt sich die Adressen.
  def mit_arxiv(&)
    abrufe = @abrufe
    get = lambda do |url, **|
      abrufe << url
      if url.start_with?(Inbox::Bib::Arxiv::API_URL)
        SafeHttp::Antwort.new(body: ATOM, uri: URI.parse(url), content_type: "application/atom+xml")
      else
        SafeHttp::Antwort.new(body: (+"%PDF-1.5 arxiv").b, uri: URI.parse(url), content_type: "application/pdf")
      end
    end
    ersetze(SafeHttp, :get, get, &)
  end

  def mit_strategie_stub(strategie, ergebnis, &)
    ersetze(strategie, :call, ergebnis, &)
  end

  def mit_ablage(dir, &)
    ersetze(Inbox::UploadAblage, :wurzel, Pathname.new(dir), &)
  end
end
