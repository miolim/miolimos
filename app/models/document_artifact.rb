# #532 (Hans, 2026-06-08): ein festgeschriebener PDF-Stand. Seit #926 die
# EINE gemeinsame Artefakt-Schicht aller druckbaren Entitäten (Anschreiben,
# Rechnung, …) — Nummern, Signatur, Portal-Freigabe laufen hier zusammen.
class DocumentArtifact < ApplicationRecord
  belongs_to :printable, polymorphic: true
  belongs_to :creator, class_name: "Actor", optional: true

  scope :recent, -> { order(created_at: :desc) }

  # #2850 (aus immoOS #2723 übernommen; Hans dort: „Ok, bitte grundsätzlich
  # lösen."): Die Datei liegt in einer eigenen Tabelle. Wer Anhänge lädt — für
  # „gibt es einen?", Namen oder Freigabe —, bekommt sie nicht mehr mit;
  # gelesen wird sie erst über `pdf`, also beim Anzeigen, Herunterladen,
  # Weitergeben. In immoOS lud vorher eine einzelne Card 19 MB mit.
  #
  # Kein `includes(:pdf_datei)` in Listen: Das holte die Dateien wieder alle.
  # Gelöscht wird die Datei per Fremdschlüssel (ON DELETE CASCADE), ohne sie
  # vorher zu laden.
  has_one :pdf_datei, class_name: "DocumentArtifactPdf", inverse_of: :document_artifact, autosave: true

  validate :pdf_vorhanden, on: :create

  def pdf = pdf_datei&.data

  def pdf=(bytes)
    (pdf_datei || build_pdf_datei).data = bytes
  end

  private

  # Wie vorher NOT NULL an der Spalte: kein Anhang ohne Datei.
  def pdf_vorhanden
    errors.add(:pdf, :blank) if pdf_datei.nil? || pdf_datei.data.nil?
  end
end
