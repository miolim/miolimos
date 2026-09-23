# #1706 (Hans): „Bitte alle Felder, die im Brief/auf der Rechnung angezeigt
# werden (können), auch auf der Card in den Infoblock-Feldern anzeigen." Die
# festen Zeilen des Infoblocks (Rechnungsnummer, Datum, Leistungszeitraum,
# Steuernummer, Projekt) lassen sich abwählen; gemerkt wird, was AUSGEBLENDET
# ist — neue Zeilen erscheinen damit von selbst.
class InfoblockZeilenAusblenden < ActiveRecord::Migration[8.1]
  def change
    add_column :documents, :hidden_info_rows, :string, array: true, default: [], null: false
    add_column :invoices,  :hidden_info_rows, :string, array: true, default: [], null: false
  end
end
