# #532 (Hans, 2026-06-08) / #926 (2026-07-09): Document = das ANSCHREIBEN —
# Empfänger + Briefkopf + Freitext (Body-KI, erbt Editor/Versionierung/
# Wikilinks). Rechnung/Angebot sind seit #926 eine eigene Entität (Invoice);
# das gemeinsame Erstellungs-Verfahren (Parteien, Infoblock, Artefakte,
# Sperre, Render) liegt im Printable-Concern + DocumentRenderer.
# NDA und SEPA-Lastschriftmandat bleiben Spielarten des Anschreibens
# (Prosa/Formular ohne eigene Datenstruktur).
class Document < ApplicationRecord
  # #602 S1: sichtbar = eigene Dokumente + Dokumente sichtbarer Topics.
  include VisibleVia
  visible_via topic_column: :topic_id
  include Printable

  # #926: rechnung(2)/angebot(3) sind zur Invoice-Entität ausgezogen; die
  # Werte bleiben reserviert (alte Rows sind per Migration entsorgt).
  enum :kind, { brief: 0, nda: 1, lastschrift: 4 }   # #786: SEPA-Lastschriftmandat

  belongs_to :body_ki, class_name: "KnowledgeItem", foreign_key: :body_ki_uuid,
                       primary_key: :uuid, optional: true
  # #786 Inkr.2: gewählte Bankverbindung des Schuldners (= Aussteller) fürs
  # SEPA-Mandat. Optional; nil → automatisch die erste Bankverbindung.
  belongs_to :debtor_bank_account, class_name: "BankAccount", optional: true

  # #1692 (Hans): die Person, die unterschreibt — bei einer Organisation als
  # Aussteller sonst nur deren Name. Optional; leer = Aussteller wie bisher.
  belongs_to :signer, class_name: "KnowledgeItem", foreign_key: :signer_uuid,
                      primary_key: :uuid, optional: true

  validates :kind, presence: true

  # #786 Inkr.2: die fürs Mandat genutzte Bankverbindung des Schuldners
  # (= Aussteller). Gewählte, falls sie zum aktuellen Aussteller gehört;
  # sonst automatisch die erste Bankverbindung des Ausstellers.
  def effective_debtor_account
    chosen = debtor_bank_account if debtor_bank_account && debtor_bank_account.knowledge_item_uuid == issuer_uuid
    chosen || issuer&.bank_accounts&.ordered&.first
  end

  # Anrede: Override-Feld pro Dokument, sonst die Anrede des Empfängers
  # (#1090: Freitext am KI, sonst aus Geschlecht + Nachname abgeleitet;
  # ohne Angabe bleibt es beim neutralen „Sehr geehrte Damen und Herren").
  def salutation_line
    return salutation if salutation.present?
    Salutations.line_for(recipient)
  end

  # #562 (Hans): Dokument-ID für die NDA-Fußzeile: [YYYY-MM-DD-hh-mm]_[Kunde]_NDA.
  # Zeitstempel = Anlage des Dokuments (stabil je Dokument); Kunde = Empfänger,
  # dateinamenssicher (Leerraum→-, sonst nur Wort-/Bindezeichen).
  def pdf_doc_id
    stamp = (created_at || Time.current).strftime("%Y-%m-%d-%H-%M")
    kunde = recipient&.title.to_s.strip.gsub(/\s+/, "-").gsub(/[^\p{Alnum}\-_]/u, "")
    kunde = "Kunde" if kunde.blank?
    "#{stamp}_#{kunde}_NDA"
  end

  # #559 (Hans): Benennung des Dokuments = sein Betreff. nil, wenn leer.
  def display_name = subject.presence

  # #562: die NDA rendert mehrseitig mit Fußzeile (Seitenzahl + Dokument-ID).
  def print_paged? = nda?
  def print_doc_id = pdf_doc_id

  # #926 Stufe 2: Anschreiben-spezifische Merge-Schlüssel.
  # #1692: Wer unter der Linie steht. Ohne gewählten Unterzeichner der
  # Aussteller (Person oder Organisation) — so sehen alte Briefe unverändert aus.
  def signer_name
    signer&.title.presence || issuer&.title.presence
  end

  # Die Organisationszeile unter der Grußformel (DIN 5008): nur, wenn eine
  # Person für eine Organisation unterschreibt.
  def signer_organization_line
    issuer.title if signer && issuer&.organization?
  end

  # Die Funktion aus der Affiliation der Person zur Aussteller-Organisation —
  # was beim Wählen ins Rollenfeld kopiert wird (dort bleibt sie als Text).
  def affiliation_role_for(person)
    return nil unless person && issuer&.organization?
    Affiliation.active.ordered.find_by(person_uuid: person.uuid, organization_uuid: issuer.uuid)&.role.presence
  end

  # #1692 (Hans: „nur Vorschlag mit Klick"): Beim Wählen wandert die Funktion
  # aus der Affiliation ins Rollenfeld — als Text, damit eine spätere
  # Beförderung den alten Brief nicht umschreibt. nil löst beides.
  # #2871: eine Regel für Oberfläche und API.
  def unterzeichner_setzen(person)
    self.signer_uuid = person&.uuid
    self.signer_role = person ? affiliation_role_for(person).to_s : ""
  end

  # #2295 (Testaudit): Wechselt der Aussteller, passt der Unterzeichner nicht
  # mehr dazu — vorher stand „Firma B" mit „X, Geschäftsführer" von Firma A auf
  # dem Brief. Gehört die Person auch zur neuen Firma, wird nur die Funktion
  # nachgezogen; sonst fällt der Unterzeichner weg und muss neu gewählt werden.
  def unterzeichner_an_aussteller_anpassen
    return if signer_uuid.blank?
    rolle = affiliation_role_for(signer)
    if rolle
      self.signer_role = rolle.to_s
    else
      self.signer_uuid = nil
      self.signer_role = ""
    end
  end

  def merge_context
    super.merge({ "betreff" => subject.presence, "anrede" => salutation_line }.compact)
  end
end
