# #2850 (aus immoOS #2723 übernommen): Die Datei eines Anhangs, getrennt von
# seinen Angaben — siehe DocumentArtifact#pdf. Nur dort lesen und schreiben.
class DocumentArtifactPdf < ApplicationRecord
  belongs_to :document_artifact, inverse_of: :pdf_datei
end
