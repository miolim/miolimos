require "test_helper"

# #2278 R3: Antworten in Nebenfäden (und an Stellen) senden ihr Live-Update an
# die WURZEL des Gesprächs — die Aufgaben-Card abonniert `turbo_stream_from
# task`, nicht die einzelne Antwort. Vorher ging das Update nur an die
# Eltern-Antwort, die in der Aufgabe niemand abonniert: Andere offene Fenster
# sahen eine neue Antwort im Nebenfaden nicht.
class ReplyBroadcastWurzel2278Test < ActiveSupport::TestCase
  include ActionCable::TestHelper

  setup do
    @hans = create_human
    grant(@hans, "KnowledgeItem", %w[read create update])
    @task = Task.create!(title: "Wurzel", creator: @hans, status: :open,
                         description: "Text mit ==gelb|Stelle==^ab12cd34 darin.\n")
  end

  def antwort!(text, **spalten)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text,
                         topics: [], contacts: [], tags: [])
    r.update_columns(title: nil, **spalten)
    r
  end

  # Turbo sendet auf den Namen OHNE „turbo:streams:"-Vorsatz (gemessen).
  def strom(obj) = obj.to_gid_param

  test "Antwort im Nebenfaden sendet an die Aufgabe UND an die Eltern-Antwort" do
    with_isolated_miolimos_base do
      haupt = antwort!("Haupt", parent_type: "Task", parent_id_int: @task.id)
      haupt.update!(published_at: Time.current)
      neben = antwort!("Neben", parent_type: "KnowledgeItem", parent_uuid: haupt.uuid)
      assert_equal @task, neben.faden_wurzel
      # #2321: 3 statt 2 — die erste Antwort eröffnet einen Faden, dann lädt
      # zusätzlich die Liste einer offenen Nebenfäden-Card nach.
      assert_broadcasts(strom(@task), 3) do
        assert_broadcasts(strom(haupt), 3) { neben.update!(published_at: Time.current) }
      end
    end
  end

  test "Antwort an einer Stelle zielt auf deren eigenen Faden" do
    with_isolated_miolimos_base do
      stelle = antwort!("Frage", parent_type: "Task", parent_id_int: @task.id, bezug_anker: "ab12cd34")
      assert_broadcasts(strom(@task), 3) { stelle.update!(published_at: Time.current) }   # #2321: +Feed
      nachrichten = broadcasts(strom(@task)).join
      assert_includes nachrichten, "nebenfaeden_feed_task-#{@task.id}"
      assert_includes nachrichten, "stelle_liste_task-#{@task.id}_ab12cd34"
      assert_includes nachrichten, "stelle_zahl_task-#{@task.id}_ab12cd34"
      assert_not_includes nachrichten, "task_replies_list_frame_#{@task.id}"
    end
  end

  # #2321: Eine weitere Antwort in einem BESTEHENDEN Faden lädt nur dessen
  # Liste nach — die Feed-Liste bleibt stehen (sonst sprängen dort bei jeder
  # Antwort Scrollstand und offene Eingaben).
  test "#2321: zweite Antwort im selben Faden stößt die Nebenfäden-Card nicht an" do
    with_isolated_miolimos_base do
      erste = antwort!("Frage", parent_type: "Task", parent_id_int: @task.id, bezug_anker: "ab12cd34")
      erste.update!(published_at: Time.current)
      zweite = antwort!("Nachfrage", parent_type: "Task", parent_id_int: @task.id, bezug_anker: "ab12cd34")
      assert_broadcasts(strom(@task), 2) { zweite.update!(published_at: Time.current) }
    end
  end
end
