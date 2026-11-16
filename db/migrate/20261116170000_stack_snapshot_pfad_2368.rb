# #2368 (Hans): „Zuletzt geöffnet" für Stacks. Ein gespeicherter Stack kennt
# bisher nur sein Fach (history_key), nicht die Seite, auf der er lag. Die
# Seitenleiste braucht die Seite, um ihn dort wiederherzustellen.
class StackSnapshotPfad2368 < ActiveRecord::Migration[8.1]
  def change
    add_column :stack_snapshots, :pfad, :string
    add_index :stack_snapshots, [:actor_id, :saved_at]
  end
end
