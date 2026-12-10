# #2850 (aus immoOS #2723 übernommen): Die PDF-Datei eines Anhangs zieht in
# eine eigene Tabelle. Bisher lag sie als Spalte in `document_artifacts`, und
# jede Stelle, die Anhänge lud, holte die Datei mit (in immoOS 227 MB in der
# Tabelle). Jetzt holt sie nur, wer `DocumentArtifact#pdf` liest.
class MoveDocumentArtifactPdfToOwnTable < ActiveRecord::Migration[8.1]
  def up
    create_table :document_artifact_pdfs do |t|
      t.references :document_artifact, null: false, index: { unique: true },
                                       foreign_key: { on_delete: :cascade }
      t.binary :data, null: false
    end
    execute <<~SQL
      INSERT INTO document_artifact_pdfs (document_artifact_id, data)
      SELECT id, pdf FROM document_artifacts
    SQL
    remove_column :document_artifacts, :pdf
  end

  def down
    add_column :document_artifacts, :pdf, :binary
    execute <<~SQL
      UPDATE document_artifacts a SET pdf = p.data
      FROM document_artifact_pdfs p WHERE p.document_artifact_id = a.id
    SQL
    change_column_null :document_artifacts, :pdf, false
    drop_table :document_artifact_pdfs
  end
end
