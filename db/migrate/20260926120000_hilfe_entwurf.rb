# immoOS #1734 (Hans): „Ich würde gern ein gestuftes Verfahren für Hilfetexte
# haben, bei dem wie bei Aufgaben zwischen Entwurf und Veröffentlichung
# unterschieden wird."
#
# `program_body` bleibt die VERÖFFENTLICHTE Fassung — alle anderen Leser sehen
# nur sie. Daneben steht höchstens ein Entwurf, den nur Administratoren sehen.
# `entwurf_digest` ist das Gegenstück zu `program_digest`: der Stand beim letzten
# Abgleich mit db/help/entwuerfe/ — weicht der Entwurf davon ab, wurde er vor
# Ort geändert, und der Import lässt ihn stehen.
class HilfeEntwurf < ActiveRecord::Migration[8.1]
  def change
    add_column :help_cards, :entwurf_body, :text
    add_column :help_cards, :entwurf_digest, :string
    add_column :help_cards, :entwurf_at, :datetime
    add_reference :help_cards, :entwurf_actor, foreign_key: { to_table: :actors }, null: true
  end
end
