# #544 (Hans, 2026-06-08): eine ID-Nummer (Key-Value) am Person/Org-KI.
# `label` = Typ (Kundennummer/Steuernummer/…), `value` = Nummer. Optionale
# `counterparty` = die Gegenseite, die die Nummer vergibt (paarweise wie eine
# Kundennummer; ohne Gegenseite eigenständig wie eine Steuernummer).
# DB ist Source of Truth — keine Frontmatter-Synchronisation (#241).
class Identifier < ApplicationRecord
  belongs_to :knowledge_item, class_name: "KnowledgeItem",
             foreign_key: :knowledge_item_uuid, primary_key: :uuid
  belongs_to :counterparty, class_name: "KnowledgeItem",
             foreign_key: :counterparty_uuid, primary_key: :uuid, optional: true

  # #1094 (Hans, 2026-07-22): Vorschlagsliste der ID-Typen. Sie ist reine
  # Bequemlichkeit (das Label bleibt Freitext) — aber sie gehört an EINE
  # Stelle, damit der Editor und ContactEnrichment dieselben Typen kennen.
  TYPE_SUGGESTIONS = [
    "USt-IdNr", "Steuernummer", "Steuer-IdNr",
    "Registergericht", "Handelsregisternummer",
    "Gläubiger-Identifikationsnummer", "Kundennummer", "Vertragsnummer",
    # #1850 (aus immoOS #1491): „IBAN" stand hier als Vorschlag — also als
    # Einladung, sie doch als Kennung zu erfassen. Sie gehört an die
    # Bankverbindung.
    "Versichertennummer", "Mitgliedsnummer", "Personalnummer", "ORCID"
  ].freeze

  validates :label, presence: true
  validates :value, presence: true
  validate  :iban_gehoert_an_die_bankverbindung

  scope :ordered, -> { order(:position, :id) }
  # Alle Kennungen, die dennoch eine IBAN sind — für die Bestandsprüfung.
  scope :ibans,   -> { where("label ILIKE ?", "%iban%") }

  # #1850 (aus immoOS #1491, Hans): „Irgendwann hatten wir die IBAN aus den
  # IDs/Kennungen entfernt, damit sie nur noch als Bankverbindung erfasst
  # werden. Das hat sich aber wieder eingeschlichen."
  #
  # Eine Kontoverbindung ist kein Namensschild. Sie hat eigene Felder (BIC,
  # Kreditinstitut, Inhaber), einen eigenen Ort (BankAccount, #786) — und wenn
  # sie an zwei Stellen stehen kann, driften die beiden. Die Regel steht
  # deshalb HIER, wo keine Schreibstelle vorbeikommt, statt an jeder einzelnen.
  def self.iban_label?(label) = label.to_s.gsub(/[^A-Za-z]/, "").downcase.include?("iban")

  private

  def iban_gehoert_an_die_bankverbindung
    return unless self.class.iban_label?(label)

    errors.add(:label, :iban_als_bankverbindung)
  end
end
