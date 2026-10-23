require "test_helper"

# #2065 (Hans): „Eine Filtereinstellung auf dem Aufgabenreiter auf der Topic
# Card setzt sich nach dem Reload zurück." — Probe entlang der drei Wege, auf
# denen die Karte nach einem Neuladen entstehen kann.
class TopicFilterReload2065Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2065-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @topic = create_topic(creator: @hans, name: "Filterthema")
    @hoch = Task.create!(title: "Dringend", creator: @hans, assignee: @hans,
                         status: "open", priority: "high")
    @nied = Task.create!(title: "Irgendwann", creator: @hans, assignee: @hans,
                         status: "open", priority: "low")
    TaskTopic.create!(task: @hoch, topic: @topic, position: 1)
    TaskTopic.create!(task: @nied, topic: @topic, position: 2)
  end

  def zeilen(body)
    body.scan(/task_row_(\d+)/).flatten.map(&:to_i).uniq
  end

  def filter_setzen
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", priority: "high" }
    assert_response :ok
    assert_equal [ @hoch.id ], zeilen(@response.body), "Filter greift beim Setzen nicht"
  end

  test "gemerkt wird ueberhaupt" do
    filter_setzen
    assert_equal({ "priority" => "high" },
                 @hans.reload.pref_listen_einstellungen("topic:#{@topic.slug}:tasks"))
  end

  test "Reload-Weg A: list_card ohne Parameter" do
    filter_setzen
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks" }
    assert_equal [ @hoch.id ], zeilen(@response.body)
  end

  test "Reload-Weg B: Stapel-Wiederaufbau am Dashboard" do
    filter_setzen
    get "/dashboard", params: { stack: "list:topic:#{@topic.slug}:tasks" }
    assert_response :ok
    assert_equal [ @hoch.id ], zeilen(@response.body)
  end

  test "Reload-Weg C: die Vollansicht des Themas" do
    filter_setzen
    get "/topics/#{@topic.slug}"
    assert_response :ok
    assert_equal [ @hoch.id ], zeilen(@response.body)
  end

  test "Reload-Weg D: die Card-Route" do
    filter_setzen
    get "/topics/#{@topic.slug}/card"
    assert_response :ok
    assert_equal [ @hoch.id ], zeilen(@response.body)
  end

  # ── Die eigentliche Ursache ──────────────────────────────────────────
  # Alle Wege oben waren grün; der Fehler steckte woanders. Im Browser
  # gemessen (390 px, os.miolim.de): Ein Klick auf einen Umschalter erzeugte
  # DREI Anfragen, und eine trug `Sec-Purpose: prefetch` mit der Adresse des
  # NÄCHSTEN Umschaltzustands. Turbo 8 holt Linkziele beim Zeigen vorab; auf
  # dem Handy löst die Berührung das aus. Der Server merkte sich damit den
  # Zustand, den der Nutzer gerade nicht gewählt hatte — beim Alle/Stack-
  # Umschalter einen leeren Wert, also zurück auf die Vorgabe.
  #
  # Die Regel dahinter ist größer als dieser Fehler: Ein Prefetch ist eine
  # echte Anfrage, aber keine Absicht. Ein GET, das etwas merkt, muss ihn
  # ausnehmen.
  PREFETCH = { "X-Sec-Purpose" => "prefetch" }.freeze

  test "ein Prefetch merkt sich nichts" do
    filter_setzen
    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", priority: "low" }, headers: PREFETCH
    assert_response :ok
    assert_equal({ "priority" => "high" },
                 @hans.reload.pref_listen_einstellungen("topic:#{@topic.slug}:tasks"),
                 "der vorab geholte Zustand darf die gemerkte Sicht nicht ersetzen")
  end

  # Chrome schickt bei Speculation Rules `Sec-Purpose: prefetch;…` mit Zusatz.
  test "auch Sec-Purpose mit Zusatz zaehlt als Prefetch" do
    filter_setzen
    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", priority: "" },
        headers: { "Sec-Purpose" => "prefetch;anonymous-client-ip" }
    assert_equal({ "priority" => "high" },
                 @hans.reload.pref_listen_einstellungen("topic:#{@topic.slug}:tasks"))
  end

  # Der genaue Fall aus Hans' Meldung: Stapel-Modus an, dann holt Turbo die
  # Adresse des nächsten Zustands (leer) vorab.
  test "der Alle-Stack-Umschalter uebersteht den Prefetch des Gegenzustands" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", stack_only: "1" }
    assert_equal "1", @hans.reload.pref_listen_einstellungen("topic:#{@topic.slug}:tasks")["stack_only"]

    get "/topics/#{@topic.slug}", params: { tab: "tasks", stack_only: "" }, headers: PREFETCH
    assert_equal "1", @hans.reload.pref_listen_einstellungen("topic:#{@topic.slug}:tasks")["stack_only"],
                 "der Prefetch des Gegenzustands hat den Modus geloescht"

    get "/dashboard", params: { stack: "list:topic:#{@topic.slug}:tasks" }
    assert_includes @response.body, "stack-only", "der Modus muss auch gerendert ankommen"
  end

  # Ein echter Klick muss weiterhin merken — sonst hätte ich den Fehler nur
  # gegen seinen Zweck getauscht.
  test "ohne Prefetch-Kopf wird weiterhin gemerkt" do
    filter_setzen
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", priority: "low" }
    assert_equal({ "priority" => "low" },
                 @hans.reload.pref_listen_einstellungen("topic:#{@topic.slug}:tasks"))
  end
end
