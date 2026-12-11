require "test_helper"

# #941: das Verfahren (#926) direkt testen — Verzweigung plain/paged nach
# den Modell-Hooks + archive! (PDF → optional Signatur → Artefakt).
# DocumentPdf/DocumentSigner werden gestubbt (kein Chrome/venv nötig).
class DocumentRendererTest < ActiveSupport::TestCase
  def stub_singleton(mod, name, impl)
    original = mod.method(name)
    mod.define_singleton_method(name, impl)
    yield
  ensure
    mod.singleton_class.send(:remove_method, name) rescue nil
    mod.define_singleton_method(name, original) if original
  end

  test "pdf: Brief nutzt den CLI-Render, NDA den paged-Render mit Fußzeile" do
    calls = []
    stub_singleton(DocumentPdf, :render, ->(html) { calls << [:render]; "PLAIN" }) do
      stub_singleton(DocumentPdf, :render_paged, ->(html, footer_html: nil, **) { calls << [:paged, footer_html]; "PAGED" }) do
        brief = Document.new(kind: :brief)
        nda   = Document.new(kind: :nda, created_at: Time.current)
        assert_equal "PLAIN", DocumentRenderer.pdf(brief, "<html/>")
        assert_equal "PAGED", DocumentRenderer.pdf(nda, "<html/>")
      end
    end
    assert_equal :render, calls[0][0]
    assert_equal :paged,  calls[1][0]
    assert_includes calls[1][1], "_NDA", "NDA-Fußzeile muss die Dokument-ID tragen"
    assert_includes calls[1][1], "pageNumber"
  end

  # #2875 (Hans): „Seitenzahl und aktuelle Seite angeben, wenn es mehr als eine
  # Seite, also mindestens 2 Seiten sind" — dann ein zweiter Render mit
  # Fußzeile und CSS-Rändern.
  def falsches_pdf(seiten) = "%PDF-1.4\n" + (["<< /Type /Page /Parent 2 0 R >>"] * seiten).join("\n") + "\n<< /Type /Pages /Count #{seiten} >>"

  test "pdf: eine Seite bleibt beim CLI-Render, ab zwei kommt die Seitenzahl" do
    { 1 => nil, 2 => true, 3 => true }.each do |seiten, erwartet_paged|
      paged = nil
      cli = falsches_pdf(seiten)   # vorher berechnen: der Stub läuft im Kontext von DocumentPdf
      stub_singleton(DocumentPdf, :render, ->(html) { cli }) do
        stub_singleton(DocumentPdf, :render_paged, ->(html, footer_html: nil, css_raender: false, **) { paged = [footer_html, css_raender]; "PAGED" }) do
          ergebnis = DocumentRenderer.pdf(Document.new(kind: :brief), "<html/>")
          assert_equal(erwartet_paged ? "PAGED" : cli, ergebnis)
        end
      end
      if erwartet_paged
        assert_includes paged[0], "totalPages"
        assert paged[1], "Ränder aus dem @page-CSS (Seite 1 oben randlos)"
      else
        assert_nil paged
      end
    end
  end

  test "DocumentPdf.seiten zählt Seiten-Objekte, nicht den Seitenbaum" do
    assert_equal 3, DocumentPdf.seiten(falsches_pdf(3))
    assert_equal 1, DocumentPdf.seiten(falsches_pdf(1))
  end

  test "Print-Theme: Ränder gelten nur für die DIN-Seite (benannte Seite), nicht für die NDA" do
    theme = ApplicationController.render(partial: "documents/print_theme")
    assert_match(/@page din \{ margin: 20mm 0 20mm 0; \}/, theme)
    assert_match(/@page din:first \{ margin: 0 0 20mm 0; \}/, theme)
    assert_match(/\.din-page \{\s*page: din;/, theme)
    assert_match(/@page \{ size: A4; margin: 0; \}/, theme, "ohne Namen bleibt die Seite randlos (NDA setzt ihre Ränder selbst)")
  end

  test "pdf: Invoice (print_paged? false) nutzt den CLI-Render" do
    stub_singleton(DocumentPdf, :render, ->(html) { "PLAIN" }) do
      assert_equal "PLAIN", DocumentRenderer.pdf(Invoice.new(kind: :rechnung), "<html/>")
    end
  end

  test "archive!: legt Artefakt an; signiert nur, wenn das Setup da ist" do
    hans = create_human
    doc  = Document.create!(kind: :brief, status: :final)
    stub_singleton(DocumentPdf, :render, ->(html) { "PDFBYTES" }) do
      stub_singleton(DocumentSigner, :available?, -> { false }) do
        art = DocumentRenderer.archive!(doc, "<html/>", creator: hans)
        assert_equal "PDFBYTES", art.pdf
        refute art.signed
        assert_equal "Document", art.printable_type
      end
      stub_singleton(DocumentSigner, :available?, -> { true }) do
        stub_singleton(DocumentSigner, :sign, ->(bytes, reason:) { "SIGNED:#{bytes}" }) do
          art = DocumentRenderer.archive!(doc, "<html/>", creator: hans)
          assert art.signed
          assert_equal "SIGNED:PDFBYTES", art.pdf
        end
      end
    end
    assert_equal 2, doc.document_artifacts.count
  end
end
