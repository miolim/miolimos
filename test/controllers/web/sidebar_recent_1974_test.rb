require "test_helper"

# #1974 (Hans): Eine angelegte Zuletzt-geöffnet-Liste muss in der Leiste
# erscheinen — und in den Einstellungen mit Art und Länge einstellbar sein.
class SidebarRecent1974Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-1974-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Task Topic Actor KnowledgeItem Source].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @task = Task.create!(title: "Zuletzt angesehene Aufgabe", creator: @hans, status: :open)
    ActorView.create!(actor: @hans, viewable_type: "Task", viewable_id: @task.id.to_s,
                      viewed_at: 10.minutes.ago, duration_ms: 5000)
  end

  def liste_anlegen(art:, anzahl:, token: "a1b2c3d4")
    @hans.pruefe_vorlieben(
      "sidebar_recent_lists" => { token => { "art" => art, "anzahl" => anzahl } },
      "sidebar_layout" => { "pinned" => "recent:#{token}", "scroll" => "", "hidden" => "" }
    )
    @hans.save!
  end

  test "#1974: die Leiste zeigt die zuletzt geoeffneten Aufgaben" do
    liste_anlegen(art: "task", anzahl: 5)
    get "/dashboard"
    assert_response :success
    assert_includes @response.body, @task.title
    assert_match(/data-blade-link-kind-value="task"/, @response.body,
                 "die Zeile oeffnet die Card im Stapel")
  end

  test "#1974: ohne Aufrufe rendert die Liste nichts" do
    ActorView.where(actor: @hans).delete_all
    liste_anlegen(art: "task", anzahl: 5)
    get "/dashboard"
    assert_response :success
    assert_not_includes @response.body, @task.title
  end

  # Eine Liste, deren Beschreibung fehlt, darf die Leiste nicht zerreißen.
  test "#1974: ein Eintrag ohne Beschreibung wird einfach nicht gezeigt" do
    @hans.pruefe_vorlieben("sidebar_layout" => { "pinned" => "recent:ffffffff", "scroll" => "", "hidden" => "" })
    @hans.save!
    get "/dashboard"
    assert_response :success
  end

  test "#1974: die Einstellungen bieten Art und Laenge an" do
    liste_anlegen(art: "source", anzahl: 7)
    # Die Vorlieben sind ein eigenes Blade, nicht die Settings-Seite selbst.
    get "/settings/blade/preferences"
    assert_response :success
    assert_match(/name="preferences\[sidebar_recent_lists\]\[a1b2c3d4\]\[art\]"/, @response.body)
    assert_match(/name="preferences\[sidebar_recent_lists\]\[a1b2c3d4\]\[anzahl\]"[^>]*value="7"/, @response.body)
    # Alle Arten stehen zur Wahl.
    ZuletztGeoeffnet.schluessel.each do |art|
      assert_match(/<option value="#{art}"/, @response.body, "Art #{art} fehlt in der Auswahl")
    end
  end

  # Der alte Eintrag bleibt, was er war — für niemanden ändert sich etwas.
  test "#1974: der bisherige Themen-Eintrag funktioniert unveraendert" do
    thema = create_topic(creator: @hans, name: "Altes Thema")
    ActorView.create!(actor: @hans, viewable_type: "Topic", viewable_id: thema.id.to_s,
                      viewed_at: 5.minutes.ago, duration_ms: 5000)
    @hans.pruefe_vorlieben("sidebar_layout" => { "pinned" => "recent_topics", "scroll" => "", "hidden" => "" })
    @hans.save!
    get "/dashboard"
    assert_includes @response.body, thema.name
  end

  # #1974 R2 (Hans): „Der Eintrag wird in den Einstellungen zwar zunächst
  # erstellt, nach dem Speichern ist er aber wieder weg…"
  #
  # Meine ersten Tests riefen `pruefe_vorlieben` DIREKT — sie liefen also am
  # Formularweg vorbei und blieben grün, während der Controller den Wert still
  # verwarf (er stand nicht in der Permit-Liste). Genau davor warnt der
  # Kommentar in settings/preferences_controller seit #1851/#1916. Dieser Test
  # geht deshalb durch das Formular, nicht am Modell vorbei.
  test "#1974: eine im Formular angelegte Liste ueberlebt das Speichern" do
    patch "/settings/preferences", params: { preferences: {
      sidebar_recent_lists: { "a1b2c3d4" => { "art" => "task", "anzahl" => "4" } },
      sidebar_layout: { "pinned" => "recent:a1b2c3d4", "scroll" => "", "hidden" => "" }
    } }
    @hans.reload
    assert_equal({ "art" => "task", "anzahl" => 4 }, @hans.pref_sidebar_recent_lists["a1b2c3d4"],
                 "die Liste muss nach dem Speichern noch da sein")
    assert_includes @hans.pref_sidebar_layout["pinned"], "recent:a1b2c3d4"

    get "/dashboard"
    assert_includes @response.body, @task.title, "und in der Leiste erscheinen"
  end

  test "#1974: das Formular kann eine Liste auch wieder entfernen" do
    liste_anlegen(art: "task", anzahl: 5)
    patch "/settings/preferences", params: { preferences: {
      sidebar_recent_lists: {},
      sidebar_layout: { "pinned" => "", "scroll" => "", "hidden" => "" }
    } }
    @hans.reload
    assert_empty @hans.pref_sidebar_recent_lists
  end

  # #2368 (Hans): „Zuletzt geöffnet" für Stacks — erste Card mit Symbol,
  # Zahl der weiteren Cards, Klick stellt den Stack auf seiner Seite her.
  test "#2368: die Leiste zeigt zuletzt geoeffnete Stacks mit erster Card" do
    zweite = Task.create!(title: "Zweite Card im Stack", creator: @hans, status: :open)
    StackSnapshot.create!(actor: @hans, history_key: "tasks.stack.history", dedup_key: "x",
                          trail: [ [ "task:#{@task.id}", "task:#{zweite.id}" ] ], current: 0,
                          saved_at: 5.minutes.ago, pfad: "/tasks")
    liste_anlegen(art: "stack", anzahl: 5)
    get "/dashboard"
    assert_response :success
    zeile = css_select("[data-zuletzt-stack] a").first
    assert zeile, "Stack-Zeile fehlt"
    assert_equal "/tasks?stack=#{CGI.escape("task:#{@task.id},task:#{zweite.id}")}", zeile["href"]
    assert_includes zeile.text, @task.title
    assert_includes zeile.text, "+1"
    assert_equal "#{@task.title} › #{zweite.title}", zeile["title"]
    assert_nil zeile["data-controller"], "kein blade-link: der Klick ersetzt den Stack, statt anzuhaengen"
  end
end
