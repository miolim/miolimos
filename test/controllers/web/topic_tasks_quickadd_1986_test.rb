require "test_helper"

# #1986 (Hans): „Hier kann man für Aufgaben schon gleich den Titel im Feld
# angeben. Das Feld bitte entfernen. Stattdessen zwei Icons einfügen" — ein
# Kreis-Plus für Aufgaben ohne Zuweisung, und, wenn das Thema einen
# zuständigen Agenten hat (#1920), ein Roboter-Plus für diesen.
class TopicTasksQuickadd1986Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-1986-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    %w[Task Topic KnowledgeItem Awaiting Communication Source Document].each do |res|
      grant(@hans, res, %w[read create update])
    end
    grant(@hans, "Actor", %w[read update])
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @topic = Topic.create!(name: "Anlegethema", slug: "anlege-#{SecureRandom.hex(3)}", creator: @hans)
    @agent = AgentActor.create!(name: "Bauagent", email: "ba-#{SecureRandom.hex(3)}@t.local",
                                active: true, description: "Probe")
  end

  test "das Titelfeld ist weg, der Kreis-Plus-Knopf ist da" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks"
    assert_response :success
    assert_select "#task_quickadd_form input[type=text]", 0, "das Titelfeld soll weg sein"
    assert_select "#task_quickadd_form [data-ui-icon='thema_aufgabe_anlegen']", 1
    # #1986 R1: Der Knopf schickt KEIN assignee_id — fehlt es, setzt das
    # Modell den Anleger ein, und genau das ist gewollt.
    assert_select "#task_quickadd_form input[name=assignee_id]", 0
  end

  test "der Agenten-Knopf erscheint nur mit zustaendigem Agenten" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks"
    assert_select "[data-ui-icon='thema_aufgabe_an_agent']", 0

    @topic.update!(default_agent: @agent)
    get "/topics/#{@topic.slug}/list_card?tab=tasks"
    assert_select "[data-ui-icon='thema_aufgabe_an_agent']", 1
    assert_select "#task_quickadd_form input[name=assignee_id][value='#{@agent.id}']", 1
    # Der Name steht im Hinweistext, nicht nur im Katalog-Text.
    assert_select "[data-ui-icon='thema_aufgabe_an_agent'][title=?]",
                  I18n.t("tasks.quick_add_to_agent_title", name: @agent.name)
  end

  # #1986 R1 (Hans): „bitte dann doch gleich dem Ersteller zuweisen, der dann
  # ggf. die Zuweisung ändern muss." Vorher legte der Knopf ohne Zuständigen
  # an — das war meine Lesart von „noch nicht zugewiesen", Hans wollte es
  # anders. Der Test hält die Entscheidung fest.
  test "Kreis-Plus weist dem Ersteller zu und haengt die Aufgabe ans Thema" do
    assert_difference "Task.count", 1 do
      post "/tasks", params: { title: "", topic_id: @topic.id },
                     headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end
    task = Task.order(:id).last
    assert_equal @hans.id, task.assignee_id, "dem Ersteller zugewiesen"
    assert_equal "Neue Aufgabe", task.title, "Platzhalter aus #739"
    assert_includes task.topics, @topic
    assert task.published_at.present?, "ohne Agenten sofort veröffentlicht (#167)"
    # #739: die frische Card kommt mit Fokus im Titelfeld.
    assert_match(/data-focus-after-add="title"/, response.body)
  end

  test "Roboter-Plus weist dem zustaendigen Agenten zu" do
    @topic.update!(default_agent: @agent)
    post "/tasks", params: { title: "", topic_id: @topic.id, assignee_id: @agent.id },
                   headers: { "Accept" => "text/vnd.turbo-stream.html" }
    task = Task.order(:id).last
    assert_equal @agent.id, task.assignee_id
    assert task.draft?, "#167: Aufgaben an einen Agenten starten als Entwurf"
  end

  # #1986-Falle: Die Schnellanlage der Topbar schickt ein LEERES assignee_id,
  # wenn dort „Standard" steht — das muss weiter der Anleger sein, nicht
  # „niemand". Darum der eigene Parameter.
  test "ein leeres assignee_id bleibt der Default, nicht niemand" do
    post "/tasks", params: { title: "Mit Standard", topic_id: @topic.id, assignee_id: "" },
                   headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_equal @hans.id, Task.order(:id).last.assignee_id
  end
end
