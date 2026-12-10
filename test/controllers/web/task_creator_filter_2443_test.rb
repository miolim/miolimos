require "test_helper"

# #2443 (Hans): „Aufgabenlisten nach Ersteller und Adressat filtern können —
# zusätzlicher Filter hinter dem Filter-Icon." Geprüft wird der ganze Weg
# durch die Seite: Auswahl ist da, der Parameter filtert, und der gewählte
# Wert steht beim nächsten Rendern wieder in der Auswahl.
class TaskCreatorFilter2443Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2443-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @eva  = HumanActor.create!(name: "Eva", email: "eva-2443-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    %w[Topic Task Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @topic    = create_topic(creator: @hans, name: "Filterthema")
    @von_hans = Task.create!(title: "VON-HANS", creator: @hans, assignee: @hans, status: "open")
    @von_eva  = Task.create!(title: "VON-EVA",  creator: @eva,  assignee: @hans, status: "open")
    @an_eva   = Task.create!(title: "AN-EVA",   creator: @hans, assignee: @eva,  status: "open")
    [ @von_hans, @von_eva, @an_eva ].each { |t| TaskTopic.create!(task: t, topic: @topic) }
  end

  def zeilen(body) = body.scan(/task_row_(\d+)/).flatten.map(&:to_i).uniq.sort

  def gewaehlt(body, feld)
    Nokogiri::HTML(body).at_css("select[name='#{feld}'] option[selected]")&.[]("value")
  end

  test "Hauptliste: Auswahl Erstellt von ist da und filtert" do
    get list_card_tasks_path
    assert_response :success
    assert_select "select[name='creator_id'] option[value='#{@eva.id}']", text: "Eva"
    assert_equal [ @von_hans.id, @von_eva.id ].sort, zeilen(@response.body)

    get list_card_tasks_path(creator_id: @eva.id)
    assert_response :success
    assert_equal [ @von_eva.id ], zeilen(@response.body)
    assert_equal @eva.id.to_s, gewaehlt(@response.body, "creator_id")
  end

  test "Hauptliste: Ersteller und Adressat zusammen" do
    get list_card_tasks_path(creator_id: @hans.id, assignee_id: @eva.id)
    assert_equal [ @an_eva.id ], zeilen(@response.body)
  end

  test "Hauptliste: die Auswahl Zugewiesen kennt den Wert des Umschalters Andere" do
    get list_card_tasks_path(assignee_id: "others")
    assert_equal "others", gewaehlt(@response.body, "assignee_id")
  end

  test "Themen-Reiter: beide Auswahlen sind da und filtern" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", creator_id: @eva.id }
    assert_response :ok
    assert_equal [ @von_eva.id ], zeilen(@response.body)
    assert_equal @eva.id.to_s, gewaehlt(@response.body, "creator_id")

    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", creator_id: "", assignee_id: @eva.id }
    assert_equal [ @an_eva.id ], zeilen(@response.body)
    assert_equal @eva.id.to_s, gewaehlt(@response.body, "assignee_id")
  end

  # Der Stapel-Wiederaufbau rendert den Reiter ohne Controller-Lader und ohne
  # Parameter — der gemerkte Ersteller muss dort trotzdem gelten.
  test "Themen-Reiter: gemerkter Ersteller gilt auch beim Stapel-Wiederaufbau" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", creator_id: @eva.id }
    get "/dashboard", params: { stack: "list:topic:#{@topic.slug}:tasks" }
    assert_response :ok
    assert_equal [ @von_eva.id ], zeilen(@response.body)
  end

  # Die Zuweisung steht jetzt auch im Filter-Dialog. Was der Umschalter in
  # der Kopfzeile setzt (Andere/Alle), ist trotzdem kein Filter: kein
  # Zahlenzeichen, und Zurücksetzen lässt es stehen. Eine Person schon.
  def zaehler(body) = Nokogiri::HTML(body).at_css("[data-filter-zaehler]")&.text&.strip

  test "Umschalter-Werte der Zuweisung zaehlen nicht, eine Person und ein Ersteller schon" do
    [ list_card_tasks_path(assignee_id: "all"),
      "/topics/#{@topic.slug}/list_card?tab=tasks&assignee_id=others" ].each do |pfad|
      get pfad
      assert_nil zaehler(@response.body), pfad
    end
    [ list_card_tasks_path(assignee_id: @eva.id, creator_id: @hans.id),
      "/topics/#{@topic.slug}/list_card?tab=tasks&assignee_id=#{@eva.id}&creator_id=#{@hans.id}" ].each do |pfad|
      get pfad
      assert_equal "2", zaehler(@response.body), pfad
    end
  end

  # Der Zurücksetzen-Link ist der einzige, der die Filternamen LEER mitschickt.
  def zuruecksetzen(body)
    Nokogiri::HTML(body).css("a").filter_map { |a| a["data-topic-tabs-url-param"] }
            .map { |u| Rack::Utils.parse_query(URI.parse(u).query) }
            .find { |q| q["creator_id"] == "" }
  end

  test "Zuruecksetzen leert Ersteller und Person, laesst aber den Umschalter stehen" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", assignee_id: "all", creator_id: @eva.id }
    q = zuruecksetzen(@response.body)
    assert q, "Zurücksetzen-Link mit leerem creator_id fehlt"
    assert_equal "all", q["assignee_id"]

    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", assignee_id: @eva.id, creator_id: @eva.id }
    assert_equal "", zuruecksetzen(@response.body)["assignee_id"]
  end
end
