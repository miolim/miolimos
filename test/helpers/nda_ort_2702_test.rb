require "test_helper"

# #2702 (aus immoOS ffa1fb2d) (Hans): „In der Unterschriftenzeile heißt es ‚25704 Bargenstedt,
# den 3. Dezember 2026' — Bitte die Postleitzahl weglassen."
# Fixtures synthetisch.
class NdaOrt2702Test < ActionView::TestCase
  tests DocumentsHelper
  setup do
    @iss = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Muster HV", item_type: :organization,
                                 file_path: "kb/#{SecureRandom.hex(4)}.md", content_hash: SecureRandom.hex(8))
  end

  def nda_html
    doc = Document.create!(kind: :nda, issuer_uuid: @iss.uuid, document_date: Date.new(2026, 12, 3))
    render partial: "documents/render_nda", locals: { document: doc }
  end

  test "Ort ohne Postleitzahl" do
    PostalAddress.create!(knowledge_item_uuid: @iss.uuid, line1: "Dorfstr. 1", postal_code: "12345",
                          city: "Musterdorf", kind: "post")
    assert_equal "Musterdorf", document_signing_place(@iss)
    # squish: das Datumsformat %e füllt einstellige Tage mit Leerzeichen, HTML fasst sie zusammen.
    zeile = Nokogiri::HTML(nda_html).at_css(".nda-place-date").text.squish
    assert_equal "Musterdorf, den 3. Dezember 2026", zeile
  end

  test "Auslandsanschrift: Stadt, nicht das Land" do
    PostalAddress.create!(knowledge_item_uuid: @iss.uuid, line1: "Gasse 2", postal_code: "1010",
                          city: "Wien", country: "Österreich", kind: "post")
    assert_equal "Wien", document_signing_place(@iss)
  end

  test "ohne Anschrift nur das Datum" do
    assert_nil document_signing_place(@iss)
    assert_equal "3. Dezember 2026", Nokogiri::HTML(nda_html).at_css(".nda-place-date").text.squish
  end
end
