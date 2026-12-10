require "test_helper"

# #2846 (aus immoOS #1977 R1): Jede Zuletzt-Liste der Leiste steckt in einem
# Turbo-Frame, den der view-tracker über GET /actor_views/zuletzt/:token
# nachlädt. Der Token wird nur in den EIGENEN Vorlieben nachgeschlagen.
class ZuletztFrame1977Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(password: "secretsecret")
    %w[Task Topic KnowledgeItem Actor].each { |r| grant(@hans, r, %w[read update]) }
    @task = Task.create!(title: "Im Frame 1977", creator: @hans, assignee: @hans)
    ActorView.create!(actor: @hans, viewable_type: "Task", viewable_id: @task.id.to_s,
                      viewed_at: 1.minute.ago, duration_ms: 5000)
    @hans.update_preferences("sidebar_recent_lists" => { "c0ffee00" => { "art" => "task", "anzahl" => 5 } },
                             "sidebar_layout" => { "pinned" => "recent:c0ffee00", "scroll" => "", "hidden" => "" })
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  test "die Leiste rendert die Liste im nachladbaren Frame" do
    get "/dashboard"
    assert_response :success
    frame = Nokogiri::HTML5(response.body).at_css("turbo-frame[data-zuletzt-liste]")
    assert frame, "Frame vorhanden"
    assert_equal zuletzt_liste_path("c0ffee00"), frame["data-zuletzt-liste"]
    assert_includes frame.text, @task.title
  end

  test "der Endpunkt liefert den Frame mit der Liste; ein fremder Token bleibt leer" do
    get zuletzt_liste_path("c0ffee00")
    assert_response :success
    assert_includes response.body, %(id="zuletzt_liste_c0ffee00")
    assert_includes response.body, @task.title

    get zuletzt_liste_path("deadbeef")
    assert_response :success
    assert_not_includes response.body, @task.title
  end
end
