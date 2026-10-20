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
  # #1986 R2 (Hans): „Die Buttons bitte rechts außen anzeigen, das bloße Plus
  # ganz rechts außen."
  test "die Knoepfe stehen rechts, das bloße Plus ganz außen" do
    @topic.update!(default_agent: @agent)
    get "/topics/#{@topic.slug}/list_card?tab=tasks"
    assert_select "#task_quickadd_form.justify-end", 1
    reihenfolge = response.body[/<div id="task_quickadd_form".*?<\/div>\s*<\/div>/m]
                    .scan(/data-ui-icon="(thema_aufgabe_[a-z_]+)"/).flatten
    assert_equal %w[thema_aufgabe_an_agent thema_aufgabe_anlegen], reihenfolge,
                 "erst der Agent, dann das bloße Plus ganz rechts"
  end

  # #1986 R2: „Und das Agenten-Plus auch auf der Card Agent ergänzen, ganz
  # rechts in der Abschnittüberschrift-Zeile ‚Offene Aufgaben'."
  test "der Agenten-Reiter traegt den Roboter-Plus-Knopf im Abschnittskopf" do
    @topic.update!(default_agent: @agent)
    get "/topics/#{@topic.slug}/list_card?tab=agent"
    assert_response :success
    assert_select "[data-ui-icon='thema_aufgabe_an_agent']", 1
    # Genau SEIN Formular prüfen: Im selben Abschnittskopf steht schon die
    # Schnellanlage mit Titelfeld, die ebenfalls `agent_target` schickt.
    knopf_form = css_select("form").find { |f| f.to_s.include?("thema_aufgabe_an_agent") }
    assert knopf_form, "Formular des Roboter-Knopfes nicht gefunden"
    # Über den Knoten, nicht über den Text: Die Reihenfolge der Attribute im
    # gerenderten HTML ist nichts, worauf ein Test sich stützen sollte.
    assert_equal 1, knopf_form.css("input[name=agent_target][value='#{@agent.id}']").size
    assert_equal 1, knopf_form.css("input[name=topic_id][value='#{@topic.id}']").size
    assert_equal 1, knopf_form.css("input[name=assignee_id][value='#{@agent.id}']").size
  end

  test "ueber den Agenten-Abschnitt angelegt: Thema, Agent, Card offen" do
    @topic.update!(default_agent: @agent)
    post "/tasks", params: { title: "", assignee_id: @agent.id,
                             agent_target: @agent.id, topic_id: @topic.id },
                   headers: { "Accept" => "text/vnd.turbo-stream.html" }
    task = Task.order(:id).last
    assert_equal @agent.id, task.assignee_id
    assert_includes task.topics, @topic
    assert_match(/agent_tasks_#{@agent.id}/, response.body, "Zeile landet in der Agenten-Liste")
    assert_match(/data-focus-after-add="title"/, response.body, "und die Card geht auf")
  end

  test "ein leeres assignee_id bleibt der Default, nicht niemand" do
    post "/tasks", params: { title: "Mit Standard", topic_id: @topic.id, assignee_id: "" },
                   headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_equal @hans.id, Task.order(:id).last.assignee_id
  end
end
