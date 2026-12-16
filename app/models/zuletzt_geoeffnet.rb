# #1974 (Hans): „Vielleicht kann man die Funktion so verallgemeinern, dass man
# eine oder mehrere dieser Zuletzt-geöffnet Listen erzeugen kann (mit jeweils
# der Angabe, wie lang die Liste sein soll) und jeweils auswählen kann, welche
# Entität in der Liste angezeigt werden soll?"
#
# Das Verzeichnis der wählbaren Arten. Eine Art weiß dreierlei: wie sie heißt,
# wie ihre Zeile in der Leiste aussieht und wie man ihre zuletzt geöffneten
# Einträge holt.
#
# Die Daten liegen längst generisch in `actor_views` — gemessen am 15.10.2026
# stempeln aber nur fünf Kartenarten überhaupt (Aufgabe, Wissenseintrag, Thema,
# Quelle, Wartepunkt, siehe ActorView::TRACKABLE_TYPES). Eine Art ohne
# Stempel bliebe leer; deshalb stehen hier nur die vier, die Hans gewählt hat.
#
# Der Fork ergänzt seine eigenen Arten (Grundstück, Gebäude, Einheit) über
# `registriere` — dieselbe customizations-Konvention wie in #804, ohne dass
# upstream Immobilien kennen muss. Wichtig: Die Entität muss ZUSÄTZLICH in
# ActorView::TRACKABLE_TYPES stehen und ihre Card muss den view-tracker tragen,
# sonst gibt es nichts zu zeigen.
class ZuletztGeoeffnet
  Art = Struct.new(:schluessel, :label_key, :icon, :zeile, :holen, keyword_init: true)

  # Die Themen-Art ist mehr als „zuletzt geöffnet": Topic.recently_opened_for
  # rechnet Aufrufe von Aufgaben und Wissenseinträgen auf deren Thema hoch (wer
  # eine Aufgabe öffnet, hebt damit ihr Thema). Das ist der eigentliche Wert
  # dieser Liste und bleibt deshalb erhalten — die übrigen Arten zeigen schlicht
  # die eigenen Aufrufe.
  UPSTREAM = {
    "topic" => {
      label_key: "preferences.recent_arten.topic", icon: "folder",
      zeile: "shared/sidebar_recent_topic_row",
      holen: ->(actor, anzahl) { Topic.recently_opened_for(actor, limit: anzahl) }
    },
    "task" => {
      label_key: "preferences.recent_arten.task", icon: "tasks",
      zeile: "shared/sidebar_recent_row",
      holen: ->(actor, anzahl) { zuletzt(actor, Task, "Task", anzahl) }
    },
    # #2962: Wissen ohne Personen und Organisationen — die haben in der Leiste
    # ihren eigenen Eintrag und damit ihre eigene Art.
    "knowledge" => {
      label_key: "preferences.recent_arten.knowledge", icon: "knowledge",
      zeile: "shared/sidebar_recent_row",
      holen: ->(actor, anzahl) {
        zuletzt(actor, KnowledgeItem.where.not(item_type: %i[person organization]), "KnowledgeItem", anzahl, schluessel: :uuid)
      }
    },
    "person" => {
      label_key: "preferences.recent_arten.person", icon: "users",
      zeile: "shared/sidebar_recent_row",
      holen: ->(actor, anzahl) { zuletzt(actor, KnowledgeItem.persons_and_orgs, "KnowledgeItem", anzahl, schluessel: :uuid) }
    },
    "awaiting" => {
      label_key: "preferences.recent_arten.awaiting", icon: "waiting",
      zeile: "shared/sidebar_recent_row",
      holen: ->(actor, anzahl) { zuletzt(actor, Awaiting, "Awaiting", anzahl) }
    },
    "source" => {
      label_key: "preferences.recent_arten.source", icon: "quote",
      zeile: "shared/sidebar_recent_row",
      holen: ->(actor, anzahl) { zuletzt(actor, Source, "Source", anzahl) }
    },
    # #2368: Stacks haben keinen Ansichts-Stempel, sondern kommen aus dem
    # Stack-Verlauf des Servers (StackZuletzt). Die Zeile zeigt die erste Card.
    "stack" => {
      label_key: "preferences.recent_arten.stack", icon: "layers",
      zeile: "shared/sidebar_recent_stack_row",
      holen: ->(actor, anzahl) { StackZuletzt.fuer(actor, anzahl) }
    }
  }.freeze

  # #2962 (Hans): Leisten-Eintrag => Art seines Untermenüs „zuletzt geöffnet".
  # Nur Einträge, deren Cards einen Aufruf-Stempel setzen (ActorView::
  # TRACKABLE_TYPES) — ohne Stempel bliebe das Untermenü immer leer.
  LEISTE = {
    "topics"    => "topic",
    "tasks"     => "task",
    "knowledge" => "knowledge",
    "persons"   => "person",
    "sources"   => "source",
    "awaitings" => "awaiting"
  }.freeze
  UNTERMENUE_ANZAHL = 10

  class << self
    def registriere(schluessel, label_key:, icon:, zeile:, holen:)
      zusatz[schluessel.to_s] = Art.new(schluessel: schluessel.to_s, label_key: label_key,
                                        icon: icon, zeile: zeile, holen: holen)
    end

    def zusatz = @zusatz ||= {}

    def arten
      UPSTREAM.each_with_object({}) { |(k, v), h| h[k] = Art.new(schluessel: k, **v) }.merge(zusatz)
    end

    def [](schluessel) = arten[schluessel.to_s]

    def schluessel = arten.keys

    def kennt?(schluessel) = arten.key?(schluessel.to_s)

    # Die zuletzt geöffneten Einträge einer Art. Leere Liste, wenn die Art
    # unbekannt ist — eine Vorliebe kann eine Art nennen, die es (nicht mehr)
    # gibt, und eine Seitenleiste darf daran nicht zerbrechen.
    def eintraege(actor, art:, anzahl:)
      return [] if actor.nil? || anzahl.to_i <= 0
      gefunden = self[art] or return []
      Array(gefunden.holen.call(actor, anzahl.to_i))
    end

    # Der gemeinsame Weg für alle Arten ohne Sonderlogik: die jüngsten Aufrufe
    # dieser Entität, entdoppelt, in der Reihenfolge des Aufrufs. `modell` darf
    # eine eingeschränkte Relation sein (#2962: Wissen ohne Personen) — dann
    # wird erst gefiltert und danach gekürzt, sonst blieben Lücken.
    #
    # `actor_views` hält eine Zeile je ANSICHT, nicht je Objekt (#160) — wer
    # dieselbe Aufgabe zehnmal öffnet, hat zehn Zeilen. Deshalb wird großzügig
    # gelesen und danach entdoppelt; `anzahl * 20` deckt das in der Praxis ab,
    # die Grenze hält die Abfrage klein.
    def zuletzt(actor, modell, typ, anzahl, schluessel: :id)
      ids = ActorView.for_actor(actor).where(viewable_type: typ)
                     .order(viewed_at: :desc).limit(anzahl * 20)
                     .pluck(:viewable_id).uniq
      return [] if ids.empty?

      # #2167: Nach Sichtbarkeit filtern. Der Stempel allein genügt nicht —
      # ein Objekt kann nach dem Öffnen aus dem Thema gefallen sein, und
      # Altstempel von vor #2167 tragen noch Fremdes. `Sichtbarkeit.filtern`
      # statt `visible_to` direkt, weil `Source` die Regel nicht kennt.
      gefunden = Sichtbarkeit.filtern(modell.where(schluessel => ids), actor)
                             .index_by { |r| r.public_send(schluessel).to_s }
      # Reihenfolge der Aufrufe behalten; inzwischen Gelöschtes fällt weg.
      ids.filter_map { |id| gefunden[id.to_s] }.first(anzahl)
    end
  end
end
