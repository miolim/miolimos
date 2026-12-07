# #2770 (Hans/cca_builder): Organisationen bekommen eine Art (Gremium, Verbund …)
# neben der Rechtsform, und Beziehungstypen können als fester Katalog für
# Beziehungen zwischen zwei Organisationen markiert werden.
class OrgKindBeziehungsarten2770 < ActiveRecord::Migration[8.1]
  def change
    add_column :knowledge_items, :org_kind, :string
    add_column :relation_types, :fuer_organisationen, :boolean, null: false, default: false
  end
end
