# #2278 Stufe 3 (Hans: „OK, dann bitte Stufe 2 und 3 ergänzen."): Eine Antwort
# kann einen neuen Abschnitt des Gesprächs beginnen („Ab hier: …"). Der Titel
# steht an der Antwort; NULL = kein Abschnittsbeginn.
class AbschnittTitel2278 < ActiveRecord::Migration[8.1]
  def change
    add_column :knowledge_items, :abschnitt_titel, :string
  end
end
