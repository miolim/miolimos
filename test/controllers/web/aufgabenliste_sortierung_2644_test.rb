require "test_helper"

# #2644 (Hans): „Aufgabenliste soll sich Sortierung merken. Über
# Stackwechsel hinweg, Art und Richtung."
class AufgabenlisteSortierung2644Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2644-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor Awaiting].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @alpha = Task.create!(title: "Alpha 2644", creator: @hans, assignee: @hans, status: "open")
    @zebra = Task.create!(title: "Zebra 2644", creator: @hans, assignee: @hans, status: "open")
  end

  def reihenfolge(body)
    body.scan(/task_row_(\d+)/).flatten.map(&:to_i).uniq & [ @alpha.id, @zebra.id ]
  end

  test "gewaehlte Sortierung gilt beim naechsten Laden ohne Parameter" do
    get "/tasks/list_card", params: { sort: "title", dir: "desc", sort_gewaehlt: "1" }
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body)
    assert_equal({ "sort" => "title", "dir" => "desc" },
                 @hans.reload.pref_listen_einstellungen("list:tasks"))

    get "/tasks/list_card"
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body)
    knopf = @response.body[/<button[^>]*name="sort"[^>]*value="title"[^>]*>/]
    assert_includes knopf, 'aria-pressed="true"'
  end

  test "auch nach dem Stackwechsel: Wiederherstellen auf einer anderen Seite" do
    get "/tasks/list_card", params: { sort: "title", dir: "asc", sort_gewaehlt: "1" }
    get "/awaitings", params: { stack: "list:tasks" }
    assert_response :ok
    assert_equal [ @alpha.id, @zebra.id ], reihenfolge(@response.body)

    get "/tasks/list_card", params: { sort: "title", dir: "desc", sort_gewaehlt: "1" }
    get "/tasks"
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body)
  end

  test "nur eine Art gewaehlt: deren Vorgabe-Richtung, nicht die gemerkte" do
    get "/tasks/list_card", params: { sort: "title", dir: "desc", sort_gewaehlt: "1" }
    get "/tasks/list_card", params: { sort: "title", sort_gewaehlt: "1" }
    assert_equal "asc", @hans.reload.pref_listen_einstellungen("list:tasks")["dir"]
    assert_equal [ @alpha.id, @zebra.id ], reihenfolge(@response.body)
  end

  # #2839 (Hans: „nach einem Neustart wieder zurückgesetzt"): Filter-Knöpfe
  # und Umschalter tragen `sort`/`dir` vom Zeichnen mit. Ein älterer Tab
  # schrieb damit seine alte Sortierung zurück.
  test "mitgeschleppte Sortierung eines alten Tabs überschreibt die Wahl nicht" do
    get "/tasks/list_card", params: { sort: "title", dir: "desc", sort_gewaehlt: "1" }

    # Der alte Tab: Filterklick mit dem Stand von vorher.
    get "/tasks/list_card", params: { group: "time", sort: "created_at", dir: "desc", task_status: "done" }
    assert_equal({ "sort" => "title", "dir" => "desc" },
                 @hans.reload.pref_listen_einstellungen("list:tasks"))
    knopf = @response.body[/<button[^>]*name="sort"[^>]*value="title"[^>]*>/]
    assert_includes knopf, 'aria-pressed="true"', "der alte Tab zeigt ab dem Klick die gemerkte Sortierung"

    get "/tasks", params: { stack: "list:tasks" }
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body)
  end

  test "das Sortiermenü schickt die Marke, Filter und Umschalter nicht" do
    get "/tasks/list_card"
    formulare = @response.body.scan(%r{<form[^>]*action="/tasks/list_card".*?</form>}m)
    mit_marke = formulare.select { |f| f.include?('name="sort_gewaehlt"') }
    assert_equal 1, mit_marke.size
    assert_includes mit_marke.first, 'name="sort" value="title"'
    assert_not_includes @response.body[/href="[^"]*task_status=done[^"]*"/].to_s, "sort_gewaehlt"
  end

  test "Prefetch merkt nichts" do
    get "/tasks/list_card", params: { sort: "title", dir: "desc", sort_gewaehlt: "1" },
                            headers: { "Sec-Purpose" => "prefetch" }
    assert_equal({}, @hans.reload.pref_listen_einstellungen("list:tasks"))
  end
end
