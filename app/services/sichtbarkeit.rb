# #2167: Sichtbarkeit für GEMISCHTE Modellarten — mit und ohne VisibleVia.
#
# Die Zuletzt-Leiste und der Verlauf arbeiten über mehrere Modellarten hinweg
# (Aufgabe, Wissenseintrag, Quelle, Wartepunkt, Thema). Ein Teil davon kennt
# die Regel aus #602 (`visible_to`/`visible_to?`), `Source` kennt sie
# bewusst nicht — Quellen hängen nur an der Fähigkeit, nicht am Thema
# (ausdrücklich so in `app/queries/search_query.rb`).
#
# Genau daran scheitern die Wächter aus dem ApplicationController
# (`find_visible!`, `ensure_visible!`): Sie rufen `visible_to?` ohne
# Fallunterscheidung und würden an einer Quelle mit NoMethodError abbrechen.
# Deshalb hier EINE Stelle für die Unterscheidung, statt sie an vier
# Aufrufstellen zu wiederholen — eine Kopie davon hätte den nächsten neuen
# Modelltyp verpasst.
#
# Dieselbe Schnittstelle trägt die Fork (immoOS #2164, `Sichtbarkeit.filtern/
# sichtbar?`). Das ist Absicht: Der nächste Upstream-Merge dort fällt damit
# zusammen, statt zwei Fassungen desselben Gedankens zu versöhnen.
module Sichtbarkeit
  # Eine Relation auf das für den Actor Sichtbare einschränken.
  # Ohne Regel bleibt die Relation, wie sie ist.
  def self.filtern(relation, actor)
    relation.respond_to?(:visible_to) ? relation.visible_to(actor) : relation
  end

  # Ein einzelnes, schon geladenes Objekt. `nil` zählt als unsichtbar —
  # „gibt es nicht" und „darfst Du nicht sehen" sollen nach außen dasselbe
  # sein, sonst ist die Antwort ein Existenz-Orakel.
  def self.sichtbar?(record, actor)
    return false if record.nil?
    record.respond_to?(:visible_to?) ? record.visible_to?(actor) : true
  end
end
