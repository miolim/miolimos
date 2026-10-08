# #1838 (Hans): „Die API gleich jetzt anpassen" — `POST /api/v1/tasks` konnte
# kein Thema setzen, eine per API angelegte Aufgabe landete themenlos.
#
# Beim Nachrüsten zeigte sich: Die Regel, WELCHES Thema jemand anhängen darf,
# stand schon zweimal da — in AwaitingsController#sync_topics_by_ids und in
# InboxItemsController#attach_topics_from_params!, mit unterschiedlicher
# Semantik (ersetzen gegen ergänzen) und unterschiedlicher Eingabe (nur IDs
# gegen Slugs-oder-IDs). Eine dritte Kopie für die API wäre genau der Fehler,
# den #1838 gerade woanders aufgeräumt hat.
#
# Die Regel selbst stammt aus #1675 und ist eine Sicherheitsregel, keine
# Bequemlichkeit: Ein Formular (oder ein Agent) kennt nur die Themen, die der
# Handelnde SIEHT. Ein schlichtes `record.topics = …` würde deshalb
#   (a) jedes unsichtbare Thema still abhängen und
#   (b) jedes beliebige Thema per id anhängen — auch eines, in das der
#       Handelnde nichts legen darf.
module TopicZuordnung
  extend ActiveSupport::Concern

  private

  # Löst Slugs ODER IDs zu Themen auf, die `actor` anhängen DARF: sichtbar und
  # beschreibbar. Schon Verknüpftes bleibt wählbar, damit ein unveränderter
  # Formular-Absender nichts verliert. Unbekanntes und Unerlaubtes fällt
  # stillschweigend raus — wie eine nicht existente ID.
  def erlaubte_topics(rohwerte, actor:, bestand: [])
    kennungen = Array(rohwerte).map { |w| w.to_s.strip }.reject(&:blank?)
    return [] if kennungen.empty?

    gefunden = kennungen.filter_map do |kennung|
      Topic.find_by(slug: kennung) || (kennung.match?(/\A\d+\z/) && Topic.find_by(id: kennung.to_i))
    end
    gefunden.uniq.select do |topic|
      next false unless topic.visible_to?(actor)
      bestand.include?(topic) || topic.writable_by?(actor)
    end
  end

  # Setzt die Themen NEU (Formular-Semantik: was nicht mehr angehakt ist, geht
  # ab). Themen, die der Handelnde nicht sieht, bleiben unangetastet — er kann
  # sie nicht abgewählt haben, weil er sie nie gesehen hat.
  def topics_ersetzen(record, rohwerte, actor:)
    return if rohwerte.nil?
    vorhanden  = record.topics.to_a
    unsichtbar = vorhanden.reject { |t| t.visible_to?(actor) }
    record.topics = (unsichtbar + erlaubte_topics(rohwerte, actor: actor, bestand: vorhanden)).uniq
  end

  # Hängt Themen DAZU, ohne vorhandene abzuhängen (Anlege-Semantik).
  # Idempotent.
  def topics_ergaenzen(record, rohwerte, actor:)
    neu = erlaubte_topics(rohwerte, actor: actor, bestand: record.topics.to_a)
    return if neu.empty?
    record.topics = (record.topics.to_a + neu).uniq
  end
end
