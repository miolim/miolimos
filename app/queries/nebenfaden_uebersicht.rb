# #2321 (Hans): „Zu jeder Card mit Fragen oder Wissenselementen kann man eine
# weitere Card mit dem Nebenfäden-Feed öffnen." Hier steht, WELCHE Fäden eine
# Card hat und in welcher Reihenfolge — für die Feed-Card, ihren Knopf und
# die Zahl darauf. Eine Rechnung für alle drei, damit Knopf und Card nie
# Verschiedenes zählen.
#
# Was ein Faden ist (wie inline, #2278):
#   - Faden an einer markierten STELLE der Wurzel (Aufgabenbeschreibung bzw.
#     Text des Eintrags) — eltern = Wurzel, anker = Markierung,
#   - Faden an einer Stelle in einer Antwort des Hauptstroms — eltern = Antwort,
#   - Nebenfaden an einer ganzen Antwort — eltern = Antwort, anker = nil.
# Fäden in Fäden zählen nicht eigens: Sie stehen in ihrem Faden, wie inline.
#
# Zwei Reihenfolgen:
#   gruppen       — nach Auftreten auf der Card: erst die Wurzel, dann jede
#                   Antwort des Hauptstroms; darin Stellen nach Position im
#                   Text, der Nebenfaden der ganzen Antwort zuletzt (er steht
#                   inline unter ihr). Verwaiste Stellen (Markierung gelöscht)
#                   ans Ende ihrer Gruppe — verloren geht nichts.
#   zeitlich      — neueste Aktivität zuerst.
#
# Sichtbarkeit wie inline: veröffentlicht oder eigener Entwurf
# (sichtbar_fuer_leser).
class NebenfadenUebersicht
  Faden  = Struct.new(:eltern, :anker, :zahl, :zuletzt, :gruppe, keyword_init: true) do
    def stelle? = anker.present?
  end
  Gruppe = Struct.new(:antwort, :nummer, :gesamt, :faeden, keyword_init: true) do
    def wurzel? = antwort.nil?
  end

  attr_reader :wurzel

  def initialize(wurzel, viewer:)
    @wurzel = wurzel
    @viewer = viewer
  end

  def gruppen
    @gruppen ||= begin
      hauptstrom = KnowledgeItem.replies_for(@wurzel, viewer: @viewer)
      gesamt = hauptstrom.size
      kopf = Gruppe.new(antwort: nil, faeden: [])
      kopf.faeden = stellen_faeden(@wurzel, kennzahlen_wurzel, kopf)
      liste = [kopf]
      an_antworten = kennzahlen_antworten(hauptstrom)
      hauptstrom.each_with_index do |antwort, i|
        g = Gruppe.new(antwort: antwort, nummer: i + 1, gesamt: gesamt, faeden: [])
        eigene = an_antworten.fetch(antwort.uuid, {})
        g.faeden = stellen_faeden(antwort, eigene.except(nil), g)
        if (ganz = eigene[nil])
          g.faeden << Faden.new(eltern: antwort, anker: nil, zahl: ganz[0], zuletzt: ganz[1], gruppe: g)
        end
        liste << g
      end
      liste.reject { |g| g.faeden.empty? }
    end
  end

  def faeden    = gruppen.flat_map(&:faeden)
  def zeitlich  = faeden.sort_by { |f| f.zuletzt || Time.at(0) }.reverse
  def anzahl    = faeden.size
  def leer?     = anzahl.zero?

  # Nur die Zahl, für den Knopf an jeder Card — zwei COUNT-Abfragen statt
  # der ganzen Rechnung. Muss dasselbe zählen wie `anzahl`; ein Test hält
  # beide gegeneinander.
  def self.anzahl(wurzel, viewer:)
    hauptstrom = KnowledgeItem.antworten_an(wurzel).where(bezug_anker: nil).sichtbar_fuer_leser(viewer)
    an_wurzel = KnowledgeItem.antworten_an(wurzel).where.not(bezug_anker: nil)
                             .sichtbar_fuer_leser(viewer).distinct.count(:bezug_anker)
    an_antworten = KnowledgeItem.replies.where(parent_type: "KnowledgeItem", parent_uuid: hauptstrom.select(:uuid))
                                .sichtbar_fuer_leser(viewer)
                                .group(:parent_uuid, :bezug_anker).count.size
    an_wurzel + an_antworten
  end

  private

  ZULETZT = Arel.sql("MAX(COALESCE(published_at, created_at))")

  # { anker => [zahl, zuletzt] }
  def kennzahlen_wurzel
    KnowledgeItem.antworten_an(@wurzel).where.not(bezug_anker: nil).sichtbar_fuer_leser(@viewer)
                 .group(:bezug_anker).pluck(:bezug_anker, Arel.sql("COUNT(*)"), ZULETZT)
                 .to_h { |anker, zahl, zuletzt| [anker, [zahl, zuletzt]] }
  end

  # { antwort_uuid => { anker_oder_nil => [zahl, zuletzt] } } — eine Abfrage.
  def kennzahlen_antworten(hauptstrom)
    return {} if hauptstrom.empty?
    KnowledgeItem.replies.where(parent_type: "KnowledgeItem", parent_uuid: hauptstrom.map(&:uuid))
                 .sichtbar_fuer_leser(@viewer)
                 .group(:parent_uuid, :bezug_anker)
                 .pluck(:parent_uuid, :bezug_anker, Arel.sql("COUNT(*)"), ZULETZT)
                 .each_with_object(Hash.new { |h, k| h[k] = {} }) { |(uuid, anker, zahl, zuletzt), h| h[uuid][anker] = [zahl, zuletzt] }
  end

  def stellen_faeden(eltern, zahlen, gruppe)
    zahlen.map { |anker, (zahl, zuletzt)| Faden.new(eltern: eltern, anker: anker, zahl: zahl, zuletzt: zuletzt, gruppe: gruppe) }
          .sort_by { |f| [KnowledgeItem.stellen_position(eltern, f.anker) || Float::INFINITY, f.anker] }
  end
end
