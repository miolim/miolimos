# #2278 R3 (Hans: „Gern A, bitte."): Nebenfaden an einer STELLE — eine Antwort
# merkt sich, zu welcher markierten Stelle ihres Elternteils sie gehört
# (Aufgabenbeschreibung oder Antwort). NULL = Hauptstrom bzw. Nebenfaden an
# der ganzen Antwort; gesetzt = Faden an der Markierung `^<bezug_anker>`.
class BezugAnkerStellenFaden2278 < ActiveRecord::Migration[8.1]
  def change
    add_column :knowledge_items, :bezug_anker, :string
    add_index  :knowledge_items, :bezug_anker, where: "bezug_anker IS NOT NULL"
  end
end
