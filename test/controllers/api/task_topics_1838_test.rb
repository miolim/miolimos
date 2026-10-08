require "test_helper"

# #1838 (Hans): „Die API gleich jetzt anpassen." `POST /api/v1/tasks` konnte
# kein Thema setzen — eine per API angelegte Aufgabe landete themenlos im
# Posteingang, das Thema musste von Hand nachgetragen werden.
#
# Der heikle Teil ist nicht das Setzen, sondern die Regel aus #1675: Ein Agent
# darf nur dort ablegen, wo er sehen UND schreiben darf. Die Hälfte der Tests
# hier prüft deshalb, was NICHT geht.
class TaskTopics1838Test < ActionDispatch::IntegrationTest
  setup do
    @agent = AgentActor.create!(name: "api-#{SecureRandom.hex(3)}", description: "Testagent")
    grant(@agent, "Task",  %w[read create update])
    grant(@agent, "Topic", %w[read create update])
    @token = ApiToken.issue!(actor: @agent, name: "Test").token
    @hans  = HumanActor.create!(name: "Hans", email: "h-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
    @offen = Topic.create!(name: "Schuliq", slug: "schuliq-#{SecureRandom.hex(3)}",
                           creator: @hans, visibility: :internal_public)
  end

  def kopf = { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }

  def anlegen(nutzlast)
    post "/api/v1/tasks", params: nutzlast.to_json, headers: kopf
    JSON.parse(@response.body)["data"]
  end

  test "eine Aufgabe laesst sich mit Thema anlegen — per Slug" do
    daten = anlegen(title: "Mit Thema", topic_ids: [ @offen.slug ])
    assert_response :created
    assert_equal [ @offen.slug ], daten["topics"]
    assert_equal [ @offen.id ], Task.find(daten["id"]).topics.pluck(:id)
  end

  test "auch per Zahlen-Id" do
    daten = anlegen(title: "Mit Id", topic_ids: [ @offen.id ])
    assert_equal [ @offen.slug ], daten["topics"]
  end

  test "ohne topic_ids bleibt alles wie bisher" do
    daten = anlegen(title: "Ohne Thema")
    assert_response :created
    assert_equal [], daten["topics"]
  end

  test "ein unbekanntes Thema faellt still raus, die Aufgabe entsteht trotzdem" do
    daten = anlegen(title: "Unbekannt", topic_ids: [ "gibtsnicht", @offen.slug ])
    assert_response :created
    assert_equal [ @offen.slug ], daten["topics"]
  end

  # Der eigentliche Grund für diesen Test: topic_ids ist eine Eingabe von
  # außen. Ohne Prüfung landete die Aufgabe in jedem Thema, dessen Slug man
  # errät.
  #
  # Gemessen wird das an einem MENSCHEN, nicht am Agenten: AgentActors sind
  # von der Sichtbarkeits- und Schreibprüfung bewusst ausgenommen
  # (Actor#visibility_exempt?, #602 S3 — „die arbeiten themenübergreifend und
  # sind übers Capability-System gegated"). Für sie ändert die Regel nichts;
  # für jeden anderen Token-Inhaber ist sie der Riegel.
  test "ein Thema, das der Handelnde nicht sehen darf, wird NICHT angehaengt" do
    mensch = HumanActor.create!(name: "Mitarbeit", email: "m-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :member)
    grant(mensch, "Task", %w[read create update])
    grant(mensch, "Topic", %w[read])
    token = ApiToken.issue!(actor: mensch, name: "Test").token
    geheim = Topic.create!(name: "Geheim", slug: "geheim-#{SecureRandom.hex(3)}",
                           creator: @hans, visibility: :members_only)
    assert_not geheim.visible_to?(mensch), "Vorbedingung: das Thema ist für ihn unsichtbar"

    post "/api/v1/tasks", params: { title: "Versuch", topic_ids: [ geheim.slug ] }.to_json,
         headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    assert_response :created
    daten = JSON.parse(@response.body)["data"]
    assert_equal [], daten["topics"]
    assert_empty Task.find(daten["id"]).topics
  end

  # Sichtbar, aber nur lesbar: auch das reicht nicht zum Ablegen.
  test "ein Thema, in das der Handelnde nicht schreiben darf, wird NICHT angehaengt" do
    gast = HumanActor.create!(name: "Gast", email: "g-#{SecureRandom.hex(3)}@t.local",
                              password: "secretsecret", role: :guest)
    grant(gast, "Task", %w[read create update])
    grant(gast, "Topic", %w[read])
    token = ApiToken.issue!(actor: gast, name: "Test").token
    assert @offen.visible_to?(gast),      "Vorbedingung: das Thema ist sichtbar"
    assert_not @offen.writable_by?(gast), "Vorbedingung: er darf dort nichts ablegen"

    post "/api/v1/tasks", params: { title: "Versuch", topic_ids: [ @offen.slug ] }.to_json,
         headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    assert_response :created
    assert_equal [], JSON.parse(@response.body)["data"]["topics"]
  end

  test "beim Aendern ersetzt die uebergebene Liste die Zuordnung" do
    daten = anlegen(title: "Wechsel", topic_ids: [ @offen.slug ])
    zweites = Topic.create!(name: "Zweites", slug: "zweites-#{SecureRandom.hex(3)}",
                            creator: @hans, visibility: :internal_public)

    patch "/api/v1/tasks/#{daten['id']}", params: { topic_ids: [ zweites.slug ] }.to_json, headers: kopf
    assert_response :success
    assert_equal [ zweites.slug ], JSON.parse(@response.body)["data"]["topics"]
  end

  # #1838: Den Weg über den nested-Endpunkt gab es schon — nur ohne jede
  # Prüfung (`Topic.find(params[:topic_id])`). Ein Mensch mit Task-Rechten
  # konnte eine Aufgabe damit in ein Thema hängen, das er nicht sehen darf.
  test "der nested-Endpunkt haengt kein unsichtbares Thema an" do
    mensch = HumanActor.create!(name: "Mitarbeit", email: "n-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :member)
    grant(mensch, "Task", %w[read create update])
    grant(mensch, "Topic", %w[read])
    token = ApiToken.issue!(actor: mensch, name: "Test").token
    kopf_m = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    geheim = Topic.create!(name: "Geheim", slug: "geheim-#{SecureRandom.hex(3)}",
                           creator: @hans, visibility: :members_only)

    post "/api/v1/tasks", params: { title: "Eigene" }.to_json, headers: kopf_m
    aufgabe_id = JSON.parse(@response.body)["data"]["id"]

    post "/api/v1/tasks/#{aufgabe_id}/topics",
         params: { topic_id: geheim.id }.to_json, headers: kopf_m
    assert_response :not_found
    assert_empty Task.find(aufgabe_id).topics
  end

  test "der nested-Endpunkt nimmt auch einen Slug" do
    daten = anlegen(title: "Nested")
    post "/api/v1/tasks/#{daten['id']}/topics",
         params: { topic_id: @offen.slug }.to_json, headers: kopf
    assert_response :created
    assert_equal [ @offen.id ], Task.find(daten["id"]).topics.pluck(:id)
  end

  test "beim Aendern ohne topic_ids bleibt die Zuordnung stehen" do
    daten = anlegen(title: "Unberuehrt", topic_ids: [ @offen.slug ])
    patch "/api/v1/tasks/#{daten['id']}", params: { title: "Neuer Titel" }.to_json, headers: kopf
    assert_response :success
    assert_equal [ @offen.slug ], JSON.parse(@response.body)["data"]["topics"]
  end
end
