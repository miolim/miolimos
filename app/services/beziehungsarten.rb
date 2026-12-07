# #2770 (Hans/cca_builder): Fester Katalog für Beziehungen zwischen zwei
# Organisationen. Der Katalog sind die RelationTypes mit
# `fuer_organisationen` (Pflege in den Einstellungen, Name + Gegenrichtung).
# Zwischen zwei Organisationen muss `kind` ein Katalogname sein; sobald eine
# Person beteiligt ist, bleibt `kind` Freitext. Ohne Katalogeintrag (andere
# Instanzen, Bestand vor #2770) gilt weiter Freitext für alle.
#
# Geprüft wird an EINER Stelle: FileProxy::Writer#update, bevor etwas
# geschrieben wird — Web-Editor und API laufen beide dort durch. Der
# Indexer (Datei → DB) prüft nicht: Die Datei ist Export, nicht Eingabe.
module Beziehungsarten
  class Unbekannt < ArgumentError
    attr_reader :bezeichnung, :gueltig, :andere_seite

    def initialize(bezeichnung, gueltig, andere_seite: nil)
      @bezeichnung  = bezeichnung
      @gueltig      = gueltig
      @andere_seite = andere_seite
      hinweis = andere_seite ? " — \"#{bezeichnung}\" is the reverse of \"#{andere_seite}\"; set it on the other organisation" : ""
      super("unknown relationship kind \"#{bezeichnung}\" between organisations#{hinweis}. " \
            "Valid kinds: #{gueltig.join(', ')}")
    end
  end

  module_function

  def katalog = RelationType.where(fuer_organisationen: true).order(:name)

  # Prüft eine Beziehungsliste (Frontmatter-Format) eines KIs vom Typ
  # `item_type` (die Quelle; nur Organisationen sind betroffen) und schreibt die Katalogschreibweise ein („mitglied von" → „Mitglied von").
  # Gibt die (ggf. normalisierte) Liste zurück; nil bleibt nil.
  def pruefen!(item_type, eintraege)
    return eintraege if eintraege.nil? || item_type.to_s != "organization"
    typen = katalog.to_a
    return eintraege if typen.empty?

    nach_name = typen.index_by { |t| t.name.downcase }
    eintraege.map do |eintrag|
      eintrag = eintrag.to_h.stringify_keys
      kind = eintrag["kind"].to_s.strip
      next eintrag if kind.empty? || !organisation?(PersonOrgSync.beziehungsziel(eintrag))

      typ = nach_name[kind.downcase]
      unless typ
        gegen = typen.find { |t| t.inverse_name.to_s.casecmp?(kind) }
        raise Unbekannt.new(kind, typen.map(&:name), andere_seite: gegen&.name)
      end
      eintrag.merge("kind" => typ.name)
    end
  end

  # Die Beschriftung aus Sicht des Ziels: Gegenrichtung aus dem Katalog,
  # sonst nil (die Anzeige fällt dann auf „<kind> von“ zurück).
  def gegenrichtung(kind, typen = nil)
    typ = typen ? typen[kind.to_s.downcase] : RelationType.find_by_label(kind)
    typ&.inverse_name.presence
  end

  def organisation?(uuid)
    uuid.present? && KnowledgeItem.where(uuid: uuid, item_type: "organization").exists?
  end
end
