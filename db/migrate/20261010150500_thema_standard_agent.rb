# #1920 (Hans): „Ich möchte für ein Topic einen Default-Agenten festlegen
# können … Wenn es einen gibt, hat der ganz links auf der Topic-Card einen
# eigenen Reiter."
#
# Ein Thema, ein zuständiger Agent. Nullable: Die meisten Themen haben keinen,
# und ohne Agenten gibt es den Reiter auch nicht.
class ThemaStandardAgent < ActiveRecord::Migration[8.1]
  def change
    add_reference :topics, :default_agent, foreign_key: { to_table: :actors },
                  null: true, index: true
  end
end
