# #1090 (Hans): Geschlecht + Briefanrede an Personen-KIs. Bis hierher war
# die Anrede ausschliesslich ein Freitext-Override PRO DOKUMENT
# (`documents.salutation`) mit dem konservativen Default „Sehr geehrte
# Damen und Herren" — der Kommentar in Document#salutation_line hat die
# fehlenden Stammdaten seit #532 explizit als Luecke gefuehrt.
#
# Aufteilung wie beim Rechtsform-Katalog (#1057, LegalForms): Katalog +
# Ableitung als Modul, bewusst KEIN Patch am KnowledgeItem — die Spalten
# `gender`/`salutation` stellt ActiveRecord selbst bereit.
#
# `gender` ist fakultativ; leer heisst „keine Angabe" und gruesst mit dem
# vollen Namen (#3048). `salutation` schlaegt als Freitext IMMER die
# Ableitung (fuer „Liebe Anna" oder Formen, die kein Katalog abbildet).
# `academic_title` (#1090 Nachtrag) steht in der Ableitung zwischen
# Frau/Herr und Nachname („Sehr geehrte Frau Prof. Dr. Meier").
module Salutations
  GENDERS = %w[female male diverse].freeze

  # Neutrale Anrede — ohne Geschlecht, fuer Organisationen und als
  # Rueckfallebene, wenn der Nachname fehlt.
  NEUTRAL = "Sehr geehrte Damen und Herren"

  def self.valid_gender?(value) = GENDERS.include?(value.to_s)

  # Die Briefanrede fuer ein Stammdaten-KI (Person oder Organisation).
  # Reihenfolge: Freitext am KI → Ableitung aus Geschlecht + Nachname →
  # voller Name → neutral. Liefert NIE nil, damit der Brief-Render immer eine
  # Zeile hat.
  def self.line_for(ki)
    return NEUTRAL if ki.nil?
    return ki.salutation if ki.salutation.present?
    return NEUTRAL unless ki.respond_to?(:person?) && ki.person?

    if ki.last_name.present?
      name = mit_titel(ki, ki.last_name)
      return "Sehr geehrte Frau #{name}" if ki.gender == "female"
      return "Sehr geehrter Herr #{name}" if ki.gender == "male"
    end

    # #3048 (aus immoOS #2906): Ohne Geschlecht, bei „divers" (§ 22 Abs. 3
    # PStG) oder ohne Nachnamen-Feld gruessen wir mit dem vollen Namen, statt
    # zu raten. Ohne Vornamen-Feld ist display_name nur der Nachname („Guten
    # Tag Mustermann") — dann der volle Titel des Kontakts.
    voll = ki.first_name.present? ? ki.display_name : (ki.title.presence || ki.display_name)
    voll.present? ? "Guten Tag #{mit_titel(ki, voll)}" : NEUTRAL
  end

  # „Prof. Dr. Meier" — akademischer Titel vor dem Namen, falls gepflegt.
  def self.mit_titel(ki, name) = [ki.academic_title.presence, name].compact.join(" ")
  private_class_method :mit_titel
end
