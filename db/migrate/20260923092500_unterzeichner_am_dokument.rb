# #1692 (Hans): Bei einer Organisation als Aussteller stand deren Name unter
# der Unterschriftslinie. Jetzt unterschreibt eine PERSON mit Funktion —
# gewählt aus den Affiliations der Organisation oder frei. Die Funktion ist
# als Text eingefroren (ein Brief ist ein Stand); beides leer = wie bisher.
class UnterzeichnerAmDokument < ActiveRecord::Migration[8.1]
  def change
    add_column :documents, :signer_uuid, :string
    add_column :documents, :signer_role, :string
  end
end
