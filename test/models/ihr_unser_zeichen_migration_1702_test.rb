require "test_helper"
require Rails.root.join("db/migrate/20260923163000_ihr_unser_zeichen_als_infofelder")

# #1702 (Hans): „ggf. Datenbestand in manuelle Infoblock-Felder überführen."
# Die Migration macht aus den festen Spalten freie Infoblock-Felder — vor den
# vorhandenen, damit im Druck nichts die Stelle wechselt. Geprüft wird die
# Migration selbst: zurück, Altdaten hinein, vor.
class IhrUnserZeichenMigration1702Test < ActiveSupport::TestCase
  test "Werte wandern als Infoblock-Felder vor die bestehenden, leere nicht" do
    migration = IhrUnserZeichenAlsInfofelder.new
    ActiveRecord::Migration.suppress_messages do
      migration.down
      conn = ActiveRecord::Base.connection
      doc_id = conn.select_value("INSERT INTO documents (kind, status, created_at, updated_at, your_ref, our_ref) " \
                                 "VALUES (0, 0, NOW(), NOW(), 'ABC-1', '  ') RETURNING id")
      conn.execute("INSERT INTO document_fields (fieldable_type, fieldable_id, label, value, position, created_at, updated_at) " \
                   "VALUES ('Document', #{doc_id}, 'Kundennr', '4711', 0, NOW(), NOW())")
      inv_id = conn.select_value("INSERT INTO invoices (kind, status, created_at, updated_at, your_ref, our_ref) " \
                                 "VALUES (2, 0, NOW(), NOW(), NULL, 'HG-2026') RETURNING id")
      ohne_id = conn.select_value("INSERT INTO invoices (kind, status, created_at, updated_at) VALUES (2, 0, NOW(), NOW()) RETURNING id")
      migration.up
      Document.reset_column_information
      Invoice.reset_column_information

      felder = DocumentField.where(fieldable_type: "Document", fieldable_id: doc_id).ordered.map { |f| [f.label, f.value] }
      assert_equal [["Ihr Zeichen", "ABC-1"], ["Kundennr", "4711"]], felder, "Ihr Zeichen zuerst, Leerraum-Wert fällt weg"
      assert_equal [["Unser Zeichen", "HG-2026"]],
                   DocumentField.where(fieldable_type: "Invoice", fieldable_id: inv_id).ordered.map { |f| [f.label, f.value] }
      assert_empty DocumentField.where(fieldable_type: "Invoice", fieldable_id: ohne_id)
      refute Document.column_names.include?("your_ref")
      refute Invoice.column_names.include?("our_ref")
    end
  end
end
