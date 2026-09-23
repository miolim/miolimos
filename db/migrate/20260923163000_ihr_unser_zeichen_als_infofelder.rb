# #1702 (Hans): „Ihr Zeichen/Unser Zeichen als dauerhaft sichtbare Felder ist
# überflüssig. Das kann einfach durch das Hinzufügen eines entsprechenden
# Feldes gelöst werden. Bitte diese Felder entfernen; ggf. Datenbestand in
# manuelle Infoblock-Felder überführen."
#
# Vorhandene Werte werden zu freien Infoblock-Feldern (document_fields) mit
# derselben Beschriftung, vor den bestehenden Feldern — im Druck stehen sie
# damit an derselben Stelle wie bisher. Danach fallen die Spalten.
class IhrUnserZeichenAlsInfofelder < ActiveRecord::Migration[8.1]
  BESCHRIFTUNG = { your_ref: "Ihr Zeichen", our_ref: "Unser Zeichen" }.freeze

  def up
    %w[documents invoices].each do |tabelle|
      typ = tabelle.classify
      select_all("SELECT id, your_ref, our_ref FROM #{tabelle} " \
                 "WHERE COALESCE(your_ref, '') <> '' OR COALESCE(our_ref, '') <> ''").each do |zeile|
        neue = BESCHRIFTUNG.filter_map { |spalte, label| [label, zeile[spalte.to_s].to_s.strip] if zeile[spalte.to_s].to_s.strip != "" }
        # Bestehende Felder rücken hinter die neuen.
        execute "UPDATE document_fields SET position = position + #{neue.size} " \
                "WHERE fieldable_type = #{quote(typ)} AND fieldable_id = #{zeile['id'].to_i}"
        neue.each_with_index do |(label, wert), i|
          execute "INSERT INTO document_fields (fieldable_type, fieldable_id, label, value, position, created_at, updated_at) " \
                  "VALUES (#{quote(typ)}, #{zeile['id'].to_i}, #{quote(label)}, #{quote(wert)}, #{i}, NOW(), NOW())"
        end
      end
      remove_column tabelle, :your_ref
      remove_column tabelle, :our_ref
    end
  end

  def down
    %w[documents invoices].each do |tabelle|
      add_column tabelle, :your_ref, :string
      add_column tabelle, :our_ref, :string
    end
    # Die Infoblock-Felder bleiben — sie sind der gültige Stand.
  end
end
