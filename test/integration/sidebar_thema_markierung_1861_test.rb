require "test_helper"

# #1861 (Hans): „Bei einem Themen-Stack wird in der Sidebar nicht das Thema
# hell hervorgehoben, sondern nav.topics."
#
# Zwei Ursachen: Der Eintrag „Themen" gilt auch für Unterseiten als aktiv
# (`/topics/schuliq`.start_with?(`/topics`)), und die Themen-Zeile selbst
# trug nur den dunklen Streifen, den #1496 für die Navigationszeilen längst
# abgeschafft hatte.
class SidebarThemaMarkierung1861Test < ActionDispatch::IntegrationTest
  HELL  = "bg-slate-50 text-slate-900 font-medium"
  DUNKEL = "bg-slate-800 text-white"

  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-1861-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Task Topic KnowledgeItem Awaiting Communication Source Document Actor].each do |r|
      grant(@hans, r, %w[read create update])
    end
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @thema = create_topic(creator: @hans, name: "Schuliq")
  end

  # Damit das Thema als Zeile in der Leiste steht, braucht es einen
  # Betrachtungs-Vermerk — daraus baut Topic.recently_opened_for die Liste.
  # Im echten Betrieb legt ihn der Client nach dem Öffnen an (ActorViews),
  # hier direkt, damit der Test die Markierung prüft und nicht die
  # Vermerk-Mechanik.
  def thema_als_zuletzt_geoeffnet
    ActorView.create!(actor_id: @hans.id, viewable_type: "Topic",
                      viewable_id: @thema.id.to_s, viewed_at: Time.current,
                      duration_ms: 1000)
  end

  # Die Zeile des offenen Themas trägt den hellen Streifen — denselben, den
  # die Navigationszeilen seit #1496 nutzen.
  test "die Zeile des offenen Themas ist hell markiert" do
    thema_als_zuletzt_geoeffnet
    get "/topics/#{@thema.slug}"
    zeile = @response.body[/<a[^>]*href="\/topics\/#{@thema.slug}"[^>]*>/]
    assert zeile, "Zeile des Themas nicht in der Leiste gefunden"
    assert_includes zeile, HELL, "die Zeile muss den hellen Streifen tragen"
    assert_not_includes zeile, DUNKEL, "der alte dunkle Streifen ist abgelöst"
  end

  # Und der Eintrag „Themen" gibt seine Markierung ab, solange das Thema
  # eine eigene Zeile hat.
  test "der Eintrag Themen ist dann NICHT markiert" do
    thema_als_zuletzt_geoeffnet
    get "/topics/#{@thema.slug}"
    eintrag = @response.body[/<a[^>]*href="\/topics"[^>]*>/]
    assert eintrag, "Eintrag „Themen“ nicht gefunden"
    assert_not_includes eintrag, HELL
  end

  # Auf der Themen-LISTE selbst bleibt der Eintrag markiert.
  test "auf der Themenliste ist der Eintrag Themen markiert" do
    get "/topics"
    assert_response :success
    eintrag = @response.body[/<a[^>]*href="\/topics"[^>]*>/]
    assert_includes eintrag, HELL
  end

  # Der Randfall, der die Markierung sonst ganz verschluckt hätte: Ist
  # „Zuletzt geöffnet" abgeschaltet, hat das Thema keine Zeile — dann bleibt
  # die Markierung beim Eintrag „Themen", statt zu verschwinden.
  test "ohne Themen-Zeile in der Leiste bleibt die Markierung bei Themen" do
    thema_als_zuletzt_geoeffnet
    @hans.update_preferences("sidebar_recent_topics_count" => 0)
    get "/topics/#{@thema.slug}"
    eintrag = @response.body[/<a[^>]*href="\/topics"[^>]*>/]
    assert_includes eintrag, HELL,
                    "ohne eigene Zeile muss der Listen-Eintrag die Markierung behalten"
  end

  # Gegenprobe zur Präzisierung: Ein anderer Eintrag, dessen Unterseiten
  # KEINE eigene Zeile haben, markiert weiter per Präfix.
  test "andere Eintraege markieren weiter auch auf ihren Unterseiten" do
    aufgabe = Task.create!(title: "Irgendwas", creator: @hans, status: "open")
    get "/tasks/#{aufgabe.id}"
    follow_redirect! if response.redirect?
    assert_response :success
    eintrag = @response.body[/<a[^>]*href="\/tasks"[^>]*>/]
    assert eintrag, "Eintrag „Aufgaben“ nicht gefunden"
    assert_includes eintrag, HELL, "für Aufgaben bleibt die Präfix-Regel richtig"
  end
end
