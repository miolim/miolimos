require "test_helper"

# #1853 (Hans): „Wenn man auf dem Aufgabenreiter auf der Thema-Card
# Einstellungen zur Anzeige/Filter macht, dann den Stack wechselt und später
# wieder zurückkommt, sind die Einstellungen wieder zurückgesetzt."
#
# Zwei Wege führen auf dieselbe Karte, und nur einer lief durch den
# Controller-Lader: `list_card` (Reiter-/Umschalter-Klick) und der
# Stapel-Wiederaufbau über `?stack=` (Seitenaufruf, Zuletzt-geöffnet).
# Gemessen vor dem Bauen: Auf dem zweiten Weg war `task_status=all`
# wirkungslos. Beide Wege werden hier geprüft.
class ListenEinstellungen1853Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-1853-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    %w[Task Topic KnowledgeItem Awaiting Communication Source Document].each do |res|
      grant(@hans, res, %w[read create update])
    end
    grant(@hans, "Actor", %w[read update])
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @topic  = Topic.create!(name: "Thema", slug: "thema-#{SecureRandom.hex(3)}", creator: @hans)
    @offen  = anlegen("OFFENE AUFGABE")
    @fertig = anlegen("FERTIGE AUFGABE", status: :done, completed_at: Time.current)
  end

  def anlegen(titel, status: :open, **rest)
    task = Task.create!(title: titel, creator: @hans, assignee: @hans, status: status, **rest)
    TaskTopic.create!(task: task, topic: @topic)
    task
  end

  def karte = TopicTasksState.karte(@topic)
  def gemerkt = @hans.reload.pref_listen_einstellungen(karte)

  test "eine Einstellung wird gemerkt und gilt beim Wiederkommen" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks&task_status=all"
    assert_response :success
    assert_equal({ "task_status" => "all" }, gemerkt)

    # Weg 1: dieselbe Karte ohne Query (Reiter-Klick nach Stapel-Wechsel).
    get "/topics/#{@topic.slug}/list_card?tab=tasks"
    assert_includes response.body, "FERTIGE AUFGABE"

    # Weg 2: Stapel-Wiederaufbau — hier lief die Einstellung vorher ins Leere.
    get "/dashboard?stack=list:topic:#{@topic.slug}"
    assert_response :success
    assert_includes response.body, "FERTIGE AUFGABE"
  end

  test "ohne gemerkte Einstellung bleibt die Vorgabe" do
    get "/dashboard?stack=list:topic:#{@topic.slug}"
    assert_includes     response.body, "OFFENE AUFGABE"
    assert_not_includes response.body, "FERTIGE AUFGABE"
  end

  test "eine Anfrage ohne Listen-Parameter leert das Gemerkte nicht" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks&task_status=all"
    get "/dashboard?stack=list:topic:#{@topic.slug}"
    get "/topics/#{@topic.slug}/list_card?tab=knowledge"
    assert_equal({ "task_status" => "all" }, gemerkt)
  end

  test "ein leerer Wert setzt die Einstellung zurueck" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks&assignee_id=all&task_status=all"
    assert_equal({ "assignee_id" => "all", "task_status" => "all" }, gemerkt)
    get "/topics/#{@topic.slug}/list_card?tab=tasks&assignee_id=&task_status=open"
    assert_equal({ "task_status" => "open" }, gemerkt)
    assert_not_includes response.body, "FERTIGE AUFGABE"
  end

  test "zwei Themen stoeren sich nicht" do
    zweites = Topic.create!(name: "Zweites", slug: "zweites-#{SecureRandom.hex(3)}", creator: @hans)
    get "/topics/#{@topic.slug}/list_card?tab=tasks&task_status=all"
    get "/topics/#{zweites.slug}/list_card?tab=tasks"
    assert_equal({ "task_status" => "all" }, gemerkt)
    assert_empty @hans.reload.pref_listen_einstellungen(TopicTasksState.karte(zweites))
  end

  # #602: In der Vorschau sieht ein Admin fremde Listen — seine Klicks dürfen
  # dort nicht in fremde Vorlieben schreiben.
  test "in der Vorschau wird nichts gemerkt" do
    admin = HumanActor.create!(name: "Admin", email: "adm-1853-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Task Topic KnowledgeItem Awaiting Communication Source Document Actor].each do |res|
      grant(admin, res, %w[read create update])
    end
    delete "/logout"
    post "/login", params: { email: admin.email, password: "secretsecret" }
    post "/preview_sessions", params: { actor_id: @hans.id }
    get "/topics/#{@topic.slug}/list_card?tab=tasks&task_status=all"
    assert_response :success
    assert_empty gemerkt
  end

  test "der Umschalter Alle/Stack steht im Reiter und wird gemerkt" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks"
    assert_response :success
    assert_select "a", text: I18n.t("tasks.stack_only_all")
    assert_not_includes response.body, "data-list-search-stack-only-value"

    get "/topics/#{@topic.slug}/list_card?tab=tasks&stack_only=1"
    assert_equal({ "stack_only" => "1" }, gemerkt)
    assert_includes response.body, "data-list-search-stack-only-value=\"true\""
    # Die Zeile sagt, zu welcher Card sie gehört — darüber blendet der
    # Browser aus.
    assert_select "li#task_row_#{@offen.id}[data-stack-uuid='task:#{@offen.id}']"

    # Und er übersteht den Stapel-Wiederaufbau.
    get "/dashboard?stack=list:topic:#{@topic.slug}"
    assert_includes response.body, "data-list-search-stack-only-value=\"true\""
  end

  test "Zuruecksetzen im Filter-Menue raeumt auch das Gemerkte auf" do
    get "/topics/#{@topic.slug}/list_card?tab=tasks&priority=high&task_status=all"
    assert_equal "high", gemerkt["priority"]

    # Der Zurücksetzen-Link schickt die Filternamen ausdrücklich leer mit —
    # sonst holte die Vorliebe den Filter sofort zurück.
    get "/topics/#{@topic.slug}/list_card?tab=tasks&task_status=all&priority=&tag="
    assert_nil gemerkt["priority"]
    assert_equal "all", gemerkt["task_status"]
  end
end
