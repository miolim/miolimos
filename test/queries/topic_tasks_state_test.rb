require "test_helper"

# #1853 (Hans): Der Zustand des Aufgaben-Reiters. Zwei Dinge werden hier
# geprüft, die vorher im Controller steckten und auf dem Stapel-Restore-Pfad
# gar nicht liefen: dass die Filter/Sortierung überhaupt greifen, und die
# Regel „Parameter gewinnt, Vorliebe füllt die Lücke".
class TopicTasksStateTest < ActiveSupport::TestCase
  setup do
    @hans   = HumanActor.create!(name: "Hans", email: "h-tts-#{SecureRandom.hex(3)}@t.local",
                                 password: "secretsecret")
    @andere = HumanActor.create!(name: "Andere", email: "a-tts-#{SecureRandom.hex(3)}@t.local",
                                 password: "secretsecret")
    @topic  = Topic.create!(name: "Thema", slug: "thema-#{SecureRandom.hex(3)}", creator: @hans)
    @meine  = anlegen("Meine Aufgabe", assignee: @hans)
    @fremde = anlegen("Fremde Aufgabe", assignee: @andere)
    @fertig = anlegen("Fertige Aufgabe", assignee: @hans, status: :done, completed_at: Time.current)
  end

  def anlegen(titel, assignee:, status: :open, **rest)
    task = Task.create!(title: titel, creator: @hans, assignee: assignee, status: status, **rest)
    TaskTopic.create!(task: task, topic: @topic)
    task
  end

  def state(params = {})
    TopicTasksState.new(topic: @topic, params: ActionController::Parameters.new(params), actor: @hans)
  end

  test "ohne Angaben: offene Aufgaben, mir oder niemandem zugewiesen" do
    s = state
    assert_equal "open", s.task_status
    assert_includes s.open_tasks, @meine
    assert_not_includes s.open_tasks, @fremde
    assert_empty s.done_tasks.to_a
  end

  test "task_status steuert, welche Listen gefuellt werden" do
    assert_includes state(task_status: "all", assignee_id: "all").done_tasks, @fertig
    assert_empty   state(task_status: "done").open_tasks.to_a
    assert_empty   state(task_status: "open").done_tasks.to_a
  end

  test "assignee_id all und others" do
    assert_includes     state(assignee_id: "all").open_tasks, @fremde
    assert_includes     state(assignee_id: "others").open_tasks, @fremde
    assert_not_includes state(assignee_id: "others").open_tasks, @meine
  end

  test "Sortierung und Richtung wirken" do
    titel = state(assignee_id: "all", sort: "title").open_tasks.map(&:title)
    assert_equal titel.sort_by(&:downcase), titel
    runter = state(assignee_id: "all", sort: "title", dir: "desc").open_tasks.map(&:title)
    assert_equal titel.reverse, runter
  end

  test "die gemerkte Einstellung springt ein, wenn der Parameter fehlt" do
    @hans.update_preferences("listen_einstellungen" => {
      TopicTasksState.karte(@topic) => { "task_status" => "all", "assignee_id" => "all" }
    })
    s = state
    assert_equal "all", s.task_status
    assert_includes s.done_tasks, @fertig
    assert_includes s.open_tasks, @fremde
  end

  test "ein mitgeschickter Parameter gewinnt gegen die Vorliebe" do
    @hans.update_preferences("listen_einstellungen" => {
      TopicTasksState.karte(@topic) => { "task_status" => "all" }
    })
    assert_equal "open", state(task_status: "open").task_status
  end

  # Der Kern von Punkt 1: Ein LEERER Wert ist eine Aussage („zurück zur
  # Vorgabe"), ein FEHLENDER nicht. Ohne diese Unterscheidung käme kein
  # Umschalter mehr aus seinem Zustand heraus.
  test "ein leerer Wert setzt zurueck, ein fehlender nicht" do
    @hans.update_preferences("listen_einstellungen" => {
      TopicTasksState.karte(@topic) => { "assignee_id" => "all" }
    })
    assert_equal "all", state.assignee_id
    assert_nil   state(assignee_id: "").assignee_id
  end

  test "die Vorliebe haengt an der Karte, nicht am Actor allein" do
    anderes = Topic.create!(name: "Zweites", slug: "zweites-#{SecureRandom.hex(3)}", creator: @hans)
    @hans.update_preferences("listen_einstellungen" => {
      TopicTasksState.karte(@topic) => { "task_status" => "all" }
    })
    assert_equal "all",  state.task_status
    assert_equal "open", TopicTasksState.new(topic: anderes, params: ActionController::Parameters.new,
                                             actor: @hans).task_status
  end

  test "stack_only ist ein Schalter, kein Filter auf dem Server" do
    assert_equal false, state.nur_stapel
    assert_equal true,  state(stack_only: "1").nur_stapel
    assert_equal false, state(stack_only: "").nur_stapel
    # Die Liste selbst bleibt vollständig — ausgeblendet wird im Browser.
    assert_includes state(stack_only: "1").open_tasks, @meine
  end

  test "werte_aus merkt nur benannte Parameter" do
    werte = TopicTasksState.werte_aus(
      ActionController::Parameters.new(task_status: "all", q: "suchtext", tab: "tasks"),
      actor: @hans, topic: @topic
    )
    assert_equal({ "task_status" => "all" }, werte)
  end

  test "parameter_dabei? erkennt auch einen leeren Wert" do
    assert TopicTasksState.parameter_dabei?(ActionController::Parameters.new(assignee_id: ""))
    assert_not TopicTasksState.parameter_dabei?(ActionController::Parameters.new(tab: "tasks"))
  end

  # #2443 (Hans): Filter "Erstellt von" - offene UND erledigte Liste.
  test "creator_id filtert beide Listen" do
    von_anderer = Task.create!(title: "Von Andere", creator: @andere, assignee: @hans, status: :open)
    TaskTopic.create!(task: von_anderer, topic: @topic)

    s = state(creator_id: @andere.id.to_s, task_status: "all")
    assert_equal [von_anderer], s.open_tasks.to_a
    assert_empty s.done_tasks.to_a

    s = state(creator_id: @hans.id.to_s, task_status: "all")
    assert_includes     s.open_tasks, @meine
    assert_not_includes s.open_tasks, von_anderer
    assert_includes     s.done_tasks, @fertig
  end

  test "creator_id wird gemerkt" do
    assert_includes TopicTasksState::MERKBARE_PARAMETER, "creator_id"
    @hans.update_preferences("listen_einstellungen" =>
      { TopicTasksState.karte(@topic) => { "creator_id" => @andere.id.to_s } })
    assert_equal @andere.id.to_s, state.creator_id
    assert_nil state(creator_id: "").creator_id
  end
end
