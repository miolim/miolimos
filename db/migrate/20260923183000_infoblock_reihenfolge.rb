# #1706 R2 (Hans): „Das Drag'n'drop sollte sich auf alle drei Typen von
# Feldern im Infoblock beziehen … und die Reihenfolge sollte sich dann auch
# im PDF wiederfinden." EINE Reihenfolge über Dokument-Zeilen, Kontakt-
# Kennungen und freie Felder — gespeichert als Schlüsselliste; nicht
# genannte (neue) Zeilen hängen sich in ihrer Standardreihenfolge an.
class InfoblockReihenfolge < ActiveRecord::Migration[8.1]
  def change
    add_column :documents, :info_row_order, :string, array: true, default: [], null: false
    add_column :invoices,  :info_row_order, :string, array: true, default: [], null: false
  end
end
