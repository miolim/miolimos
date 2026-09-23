require "test_helper"

# #1706 (Hans): „Aber Steuernummer ist nicht gleich Steuer-ID, oder?" — Nein.
# Auf die Rechnung gehören Steuernummer ODER USt-IdNr (§ 14 UStG), nicht die
# persönliche Steuer-Identifikationsnummer (§ 139b AO). Die alte Erkennung
# nahm „Steuer-IdNr" mit — und druckte Hans' persönliche ID auf jede Rechnung.
class PrintableTaxId1706Test < ActiveSupport::TestCase
  test "Steuernummer und USt-IdNr zaehlen, die persoenliche Steuer-ID nicht" do
    ja   = ["Steuernummer", "Steuer-Nr.", "St.-Nr.", "USt-IdNr", "USt-ID", "Umsatzsteuer-ID", "VAT ID"]
    nein = ["Steuer-IdNr", "Steuer-ID", "Steueridentifikationsnummer", "IdNr", "Kundennummer", "IBAN", "Versichertennummer"]
    ja.each   { |l| assert Printable.tax_id_label?(l), "#{l} gehört auf die Rechnung" }
    nein.each { |l| refute Printable.tax_id_label?(l), "#{l} gehört NICHT auf die Rechnung" }
  end

  test "issuer_tax_ids laesst die Steuer-ID des Ausstellers weg" do
    iss = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Hans", item_type: :person,
                                file_path: "kb/#{SecureRandom.hex(4)}.md", content_hash: "x")
    iss.identifiers.create!(label: "Steuernummer", value: "16/384/00325", position: 0)
    iss.identifiers.create!(label: "Steuer-IdNr",  value: "12 345 678 901", position: 1)
    invoice = Invoice.create!(kind: :rechnung, issuer_uuid: iss.uuid)
    assert_equal [["Steuernummer", "16/384/00325"]], invoice.issuer_tax_ids
  end
end
