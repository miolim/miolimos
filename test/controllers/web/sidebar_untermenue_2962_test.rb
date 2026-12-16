require "test_helper"

# #2962 (Hans): Leisten-Einträge bekommen ein Icon, das darunter die zehn
# zuletzt geöffneten dieser Art aufklappt. Nur Einträge mit Aufruf-Stempeln;
# Personen getrennt vom Wissen; der Klappzustand bleibt als Vorliebe.
class SidebarUntermenue2962Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2962-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Task Topic Actor KnowledgeItem Source Awaiting Communication].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  def gesehen(typ, id, vor:)
    ActorView.create!(actor: @hans, viewable_type: typ, viewable_id: id.to_s, viewed_at: vor.ago, duration_ms: 1000)
  end

  test "Pfeil nur an Einträgen mit Aufruf-Stempeln" do
    get "/dashboard"
    assert_response :success
    %w[topics tasks knowledge persons sources awaitings].each do |e|
      assert_includes @response.body, %(aria-controls="sidebar-untermenue-#{e}"), "#{e} hat ein Untermenü"
      assert_includes @response.body, %(src="/actor_views/untermenue/#{e}"), "#{e} lädt sein Untermenü nach"
    end
    %w[communications documents invoices calendar dashboard].each do |e|
      assert_not_includes @response.body, %(sidebar-untermenue-#{e}"), "#{e} hat kein Untermenü"
    end
    assert_includes @response.body, %(loading="lazy"), "zugeklappt lädt erst beim Aufklappen"
  end

  test "Untermenü: die zehn juengsten, neueste zuerst" do
    aufgaben = 12.times.map { |i| Task.create!(title: "Aufgabe #{i}", creator: @hans, status: :open) }
    aufgaben.each_with_index { |a, i| gesehen("Task", a.id, vor: (100 - i).minutes) }

    get "/actor_views/untermenue/tasks"
    assert_response :success
    body = @response.body
    assert_includes body, %(<turbo-frame id="untermenue_tasks")
    assert_includes body, "Aufgabe 11"
    assert_includes body, "Aufgabe 2"
    assert_not_includes body, "Aufgabe 1<", "nur zehn"
    assert_operator body.index("Aufgabe 11"), :<, body.index("Aufgabe 2")
  end

  test "Personen getrennt vom Wissen" do
    with_isolated_miolimos_base do
      notiz  = FileProxy.create(actor: @hans, title: "Eine Notiz 2962", item_type: :note, content: "x", topics: [], contacts: [], tags: [])
      person = FileProxy.create(actor: @hans, title: "Erika Muster 2962", item_type: :person, content: "x", topics: [], contacts: [], tags: [])
      gesehen("KnowledgeItem", notiz.uuid, vor: 5.minutes)
      gesehen("KnowledgeItem", person.uuid, vor: 4.minutes)

      get "/actor_views/untermenue/knowledge"
      assert_includes @response.body, "Eine Notiz 2962"
      assert_not_includes @response.body, "Erika Muster 2962"

      get "/actor_views/untermenue/persons"
      assert_includes @response.body, "Erika Muster 2962"
      assert_not_includes @response.body, "Eine Notiz 2962"
    end
  end

  test "leeres Untermenue sagt es, unbekannter Eintrag bleibt leer" do
    get "/actor_views/untermenue/sources"
    assert_response :success
    assert_includes @response.body, I18n.t("shared.sidebar.untermenue_leer")

    get "/actor_views/untermenue/gibtsnicht"
    assert_response :success
    assert_not_includes @response.body, I18n.t("shared.sidebar.untermenue_leer")
  end

  test "Klappzustand bleibt gespeichert, Unbekanntes faellt weg" do
    patch "/settings/preferences", params: { preferences: { sidebar_open_submenus: "topics,tasks,communications" } },
                                   as: :json
    assert_equal %w[topics tasks], @hans.reload.pref_sidebar_open_submenus

    get "/dashboard"
    assert_match(/aria-expanded="true"[^>]*aria-controls="sidebar-untermenue-topics"/, @response.body)
    assert_match(/aria-expanded="false"[^>]*aria-controls="sidebar-untermenue-knowledge"/, @response.body)
    assert_match(%r{src="/actor_views/untermenue/topics"[^>]*loading="eager"|loading="eager"[^>]*src="/actor_views/untermenue/topics"}, @response.body,
                 "offen gemerkt lädt sofort")
  end
end
