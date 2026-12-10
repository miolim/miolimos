require "test_helper"

# #2850 (aus immoOS #2723 übernommen): Die Datei eines Anhangs liegt in eigener
# Tabelle und wird nur gelesen, wenn jemand `pdf` fragt.
class DocumentArtifactPdf2723Test < ActiveSupport::TestCase
  PDF = "%PDF-1.4\n%%EOF\n".b

  setup do
    @inv = Invoice.create!(kind: :rechnung)
    @art = @inv.document_artifacts.create!(pdf: PDF, signed: false)
  end

  def gelesene_dateien
    n = 0
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, p|
      n += 1 if p[:sql].include?("document_artifact_pdfs") && p[:sql].start_with?("SELECT")
    end
    yield
    n
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  test "Anhänge laden und ihre Angaben lesen: die Datei bleibt in der Datenbank" do
    assert_not DocumentArtifact.column_names.include?("pdf"), "die Datei gehört nicht in document_artifacts"
    n = gelesene_dateien do
      Invoice.where(id: @inv.id).includes(:document_artifacts).to_a.each do |i|
        i.document_artifacts.each { |a| [ a.id, a.signed, a.shared_with_client, a.printable_type, a.created_at ] }
      end
    end
    assert_equal 0, n
  end

  test "pdf liest die Datei erst auf Nachfrage, gleich wie vorher" do
    a = DocumentArtifact.find(@art.id)
    assert_equal 1, gelesene_dateien { assert_equal PDF, a.pdf.b }
  end

  test "ohne Datei kein Anhang; ersetzen und Löschen gehen mit" do
    assert_not @inv.document_artifacts.build(signed: false).valid?

    a = DocumentArtifact.find(@art.id)
    a.update!(pdf: "%PDF-1.7 neu".b)
    assert_equal "%PDF-1.7 neu", DocumentArtifact.find(@art.id).pdf
    assert_equal 1, DocumentArtifactPdf.where(document_artifact_id: @art.id).count

    # Andere Felder ändern lädt die Datei nicht.
    b = DocumentArtifact.find(@art.id)
    assert_equal 0, gelesene_dateien { b.update!(shared_with_client: true) }

    @art.destroy!
    assert_not DocumentArtifactPdf.exists?(document_artifact_id: @art.id)
  end
end
