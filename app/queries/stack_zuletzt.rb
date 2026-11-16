# #2368 (Hans): „So sollte es auch eine Zuletzt geöffnet für Stacks geben.
# Dort wird die erste Card mit ihrem Symbol angezeigt." — und auf die Frage,
# ob jede Variante eine Zeile bekommt: „a)", also je erster Card nur der
# jüngste Stack. Ältere Varianten liegen im Stack-Verlauf (Uhr) dieses Stacks.
#
# Quelle ist der Stack-Verlauf auf dem Server (#816), über ALLE Fächer — damit
# stehen hier auch Stacks aus anderen Tabs und von anderen Geräten. Ein Stack
# landet dort, sobald man ihn verlässt; der gerade offene steht also nicht in
# der Liste.
#
# Ein Stack, der nur aus einer Liste besteht, fällt weg: Die Liste hat ihren
# eigenen Eintrag in der Seitenleiste, und ihren gemerkten Stack holt sie
# selbst (#1927).
class StackZuletzt
  Eintrag = Struct.new(:titel, :icon, :pfad, :weitere, :alle_titel, keyword_init: true)

  # Wie ZuletztGeoeffnet.zuletzt: großzügig lesen, danach entdoppeln.
  LESEFAKTOR = 20

  def self.fuer(actor, anzahl)
    return [] if actor.nil? || anzahl.to_i <= 0
    anzahl = anzahl.to_i

    kandidaten = []
    gesehen    = Set.new
    StackSnapshot.where(actor: actor).order(saved_at: :desc).limit(anzahl * LESEFAKTOR).each do |snap|
      karten = snap.karten
      next if karten.empty?
      next if karten.size == 1 && karten.first.start_with?("list:")
      kern = StackSnapshot.listen_kern(karten.first)
      next unless gesehen.add?(kern)
      kandidaten << [ snap, karten ]
      break if kandidaten.size >= anzahl * 2   # Puffer für Unsichtbares/Gelöschtes
    end
    return [] if kandidaten.empty?

    # EIN Aufruf für alle Titel; der Resolver filtert nach Sichtbarkeit
    # (BladeStackLoader, Current.actor) — Unzugängliches kommt als "missing".
    # Current ausdrücklich auf den Leser setzen, statt sich auf den Request
    # zu verlassen.
    aufgeloest = Current.set(actor: actor) {
      StackHistoryResolver.resolve(kandidaten.flat_map(&:last).uniq)
    }.index_by { |h| h[:uuid] }

    kandidaten.filter_map { |snap, karten|
      erste = aufgeloest[karten.first]
      next if erste.nil? || erste[:item_type] == "missing" || erste[:title].blank?
      Eintrag.new(
        titel:      erste[:title].to_s,
        icon:       StackHistoryResolver.icon_for(erste[:item_type]),
        pfad:       "#{snap.seite}?#{{ stack: karten.join(',') }.to_query}",
        weitere:    karten.size - 1,
        alle_titel: karten.filter_map { |k| aufgeloest[k]&.dig(:title).presence }
      )
    }.first(anzahl)
  end
end
