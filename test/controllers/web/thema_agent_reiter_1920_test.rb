require "test_helper"

# #1920 (Hans): „Ich möchte für ein Topic einen Default-Agenten festlegen
# können … Wenn es einen gibt, hat der ganz links auf der Topic-Card einen
# eigenen Reiter … Inhalt ist dasselbe, was auf dem Dashboard steht."
class ThemaAgentReiter1920Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-1920-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task KnowledgeItem Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @agent = AgentActor.create!(name: "Testbauer", email: "tb-#{SecureRandom.hex(3)}@t.local",
                                active: true, description: "Probe")
    @thema = create_topic(creator: @hans, name: "Agententhema")
  end

  test "ohne Agenten gibt es den Reiter nicht" do
    get "/topics/#{@thema.slug}"
    assert_response :success
    assert_no_match(/topics\/#{@thema.slug}\?tab=agent/, @response.body)
  end

  # Der ganze Weg: Formular → Controller → Modell → zurück in die Oberfläche.
  test "das Auswahlfeld setzt den Agenten wirklich" do
    get "/topics/#{@thema.slug}/properties_card"
    assert_response :success
    assert_match(/name="default_agent_id"/, @response.body)
    assert_includes @response.body, @agent.name

    post "/topics/#{@thema.slug}/set_default_agent",
         params: { default_agent_id: @agent.id },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :success
    assert_equal @agent.id, @thema.reload.default_agent_id
  end

  test "ein leerer Wert loest die Zuordnung" do
    @thema.update!(default_agent: @agent)
    post "/topics/#{@thema.slug}/set_default_agent", params: { default_agent_id: "" },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_nil @thema.reload.default_agent_id
  end

  # Nur echte, aktive Agenten — sonst könnte ein getippter Wert jeden Actor
  # zum „Agenten" des Themas machen.
  test "ein gewoehnlicher Actor wird nicht zum Agenten des Themas" do
    post "/topics/#{@thema.slug}/set_default_agent", params: { default_agent_id: @hans.id },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_nil @thema.reload.default_agent_id
  end

  test "ein abgeschalteter Agent zaehlt nicht" do
    @agent.update!(active: false)
    post "/topics/#{@thema.slug}/set_default_agent", params: { default_agent_id: @agent.id },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_nil @thema.reload.default_agent_id
  end

  test "mit Agenten steht der Reiter da, und zwar ganz links" do
    @thema.update!(default_agent: @agent)
    get "/topics/#{@thema.slug}"
    assert_response :success
    reiter = @response.body.scan(/\?tab=([a-z]+)"/).flatten
    assert_equal "agent", reiter.first, "der Agenten-Reiter muss der erste sein"
    assert_includes @response.body, @agent.name
  end

  test "der Reiter zeigt den Abschnitt des Agenten" do
    @thema.update!(default_agent: @agent)
    aufgabe = Task.create!(title: "Agentenaufgabe", creator: @hans,
                           assignee: @agent, status: "open")
    TaskTopic.create!(task: aufgabe, topic: @thema, position: 1)

    get "/topics/#{@thema.slug}/list_card", params: { tab: "agent" }
    assert_response :success
    assert_includes @response.body, "Agentenaufgabe"
    # Der Anstoß-Knopf aus dem Dashboard-Abschnitt ist dabei.
    assert_match(/request_inbox_run/, @response.body)
  end

  # Hans' Wunsch war „dasselbe wie im Dashboard"; ich habe auf dieses Thema
  # gefiltert und das so vorgeschlagen — mit einer Zeile, die den Rest nennt.
  test "fremde Aufgaben des Agenten stehen nicht drin, werden aber gezaehlt" do
    @thema.update!(default_agent: @agent)
    hier = Task.create!(title: "Hier", creator: @hans, assignee: @agent, status: "open")
    TaskTopic.create!(task: hier, topic: @thema, position: 1)
    anderes = create_topic(creator: @hans, name: "Anderswo")
    dort = Task.create!(title: "Woanders", creator: @hans, assignee: @agent, status: "open")
    TaskTopic.create!(task: dort, topic: anderes, position: 1)

    get "/topics/#{@thema.slug}/list_card", params: { tab: "agent" }
    assert_includes @response.body, "Hier"
    assert_not_includes @response.body, "Woanders"
    assert_includes @response.body, I18n.t("topics.agent_tab.ausserhalb", count: 1)
  end

  test "der Zaehler am Reiter nennt nur die Aufgaben dieses Themas" do
    @thema.update!(default_agent: @agent)
    2.times do |i|
      t = Task.create!(title: "A#{i}", creator: @hans, assignee: @agent, status: "open")
      TaskTopic.create!(task: t, topic: @thema, position: i + 1)
    end
    anderes = create_topic(creator: @hans, name: "Anderswo2")
    fremd = Task.create!(title: "Fremd", creator: @hans, assignee: @agent, status: "open")
    TaskTopic.create!(task: fremd, topic: anderes, position: 1)

    get "/topics/#{@thema.slug}"
    # Der Reiter-Zähler steht im Badge-Span direkt vor dem Icon.
    assert_match(/tab=agent"[\s\S]{0,400}?>\s*2\s*</, @response.body,
                 "der Zähler muss 2 sein, nicht 3")
  end

  # #2284 (Hans): Beim Aufrufen der Topic-Card stand im Agenten-Reiter erst
  # „kein Agent zuständig", nach „Karte neu laden" der Inhalt. Der Seitenaufruf
  # mit ?stack= rendert die Card OHNE Controller-Lader (BladeStackLoader) —
  # @agent_buendel war nil. Beide Wege müssen dasselbe zeigen.
  test "Seitenaufruf mit ?stack= zeigt im Agenten-Reiter dasselbe wie list_card" do
    @thema.update!(default_agent: @agent)
    aufgabe = Task.create!(title: "Agentenaufgabe", creator: @hans,
                           assignee: @agent, status: "open")
    TaskTopic.create!(task: aufgabe, topic: @thema, position: 1)

    get "/dashboard", params: { stack: "list:topic:#{@thema.slug}:agent" }
    assert_response :success
    assert_not_includes @response.body, I18n.t("topics.agent_tab.kein_agent")
    assert_includes @response.body, "Agentenaufgabe"
    assert_match(/request_inbox_run/, @response.body)
  end
end

