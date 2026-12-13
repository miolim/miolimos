require "test_helper"

# #2491 (Hans): Umschalter im Suchschlitz — Alles, aktuelles Projekt, Stack.
# Hier der Seitenaufbau; die Bereichsregeln selbst prüft
# test/queries/search_bereich_2491_test.rb.
class SearchBereich2491ControllerTest < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "sbc-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin, active: true)
    %w[KnowledgeItem Task Communication Topic].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @projekt = Topic.create!(name: "Projekt Umschalter", slug: "umschalter-#{SecureRandom.hex(3)}", creator: @hans, status: :active)
    @drin    = Task.create!(creator: @hans, title: "Schalterprobe drin", status: :open)
    @draus   = Task.create!(creator: @hans, title: "Schalterprobe draussen", status: :open)
    TaskTopic.create!(task: @drin, topic: @projekt)
  end

  def knoepfe = css_select("[data-such-bereiche] [data-such-bereich]").map { |k| k["data-such-bereich"] }

  test "ohne Projekt und ohne Cards gibt es keinen Umschalter" do
    get "/search", params: { q: "schalterprobe" }
    assert_response :success
    assert_empty css_select("[data-such-bereiche]")
    assert_includes response.body, "Schalterprobe draussen"
  end

  test "Umschalter bietet nur an, was der Stack hergibt" do
    get "/search", params: { q: "schalterprobe", projekt: @projekt.slug }
    assert_equal %w[alles projekt], knoepfe
    get "/search", params: { q: "schalterprobe", karten: "task:#{@drin.id}" }
    assert_equal %w[alles stack], knoepfe
    get "/search", params: { q: "schalterprobe", projekt: @projekt.slug, karten: "task:#{@drin.id}" }
    assert_equal %w[alles projekt stack], knoepfe
    assert_select "[data-such-bereich=alles][aria-pressed=true]"
    assert_select "[data-such-bereich=projekt]", text: /Projekt Umschalter/
  end

  test "Bereich Projekt zeigt nur Projekt-Treffer und nennt sich in der Marke" do
    get "/search", params: { q: "schalterprobe", bereich: "projekt", projekt: @projekt.slug }
    assert_includes response.body, "Schalterprobe drin"
    assert_not_includes response.body, "Schalterprobe draussen"
    assert_select "[data-such-bereich=projekt][aria-pressed=true]"
    assert_select "[data-such-marke-text=?]", "in Projekt Umschalter"
  end

  test "Bereich Stack zeigt nur offene Cards, Treffer tragen die Sprungmarke" do
    get "/search", params: { q: "schalterprobe", bereich: "stack", karten: "list:tasks,task:#{@draus.id}" }
    assert_includes response.body, "Schalterprobe draussen"
    assert_not_includes response.body, "Schalterprobe drin"
    assert_select "a[data-such-karte=?][data-such-treffer=?]", "task:#{@draus.id}", "schalterprobe"
    assert_select "[data-such-marke-text=?]", "im Stack"
  end

  test "ausserhalb des Stack-Bereichs tragen Treffer keine Sprungmarke" do
    get "/search", params: { q: "schalterprobe", karten: "task:#{@draus.id}" }
    assert_empty css_select("a[data-such-treffer]")
  end

  test "Bereich Projekt mit unsichtbarem Projekt faellt auf alles zurueck" do
    get "/search", params: { q: "schalterprobe", bereich: "projekt", projekt: "gibt-es-nicht" }
    assert_empty css_select("[data-such-bereiche]")
    assert_includes response.body, "Schalterprobe draussen"
    assert_select "[data-such-marke-text=?]", ""
  end

  test "ohne Treffer im Bereich bleibt der Umschalter stehen" do
    get "/search", params: { q: "draussen", bereich: "projekt", projekt: @projekt.slug }
    assert_equal %w[alles projekt], knoepfe
    assert_not_includes response.body, "Schalterprobe draussen"
  end

  test "der Link zur Ergebnis-Card traegt den Bereich im Payload" do
    get "/search", params: { q: "schalterprobe", bereich: "projekt", projekt: @projekt.slug }
    payload = SearchQuery.encode_payload("schalterprobe", "p:#{@projekt.slug}")
    assert_select "a[data-blade-link-kind-value=search_list][data-blade-link-id-value=?]", payload
  end

  test "Ergebnis-Card nennt den Bereich und zaehlt nur darin" do
    payload = SearchQuery.encode_payload("schalterprobe", "p:#{@projekt.slug}")
    get "/search/list_card", params: { p: payload }
    assert_response :success
    assert_select "article[data-uuid=?]", "list:search:#{payload}"
    assert_select "[data-such-bereich-marke]", text: "in Projekt Umschalter"
    get "/search/section", params: { p: payload, section: "tasks" }
    assert_includes response.body, "Schalterprobe drin"
    assert_not_includes response.body, "Schalterprobe draussen"
  end

  test "Ergebnis-Card eines Stack-Bereichs ueberlebt das Wiederherstellen aus der Adresse" do
    payload = SearchQuery.encode_payload("schalterprobe", "s:task:#{@draus.id}")
    get "/tasks", params: { stack: "list:tasks,task:#{@draus.id},list:search:#{payload}" }
    assert_response :success
    assert_select "article[data-uuid=?]", "list:search:#{payload}"
    assert_select "[data-such-bereich-marke]", text: "im Stack"
  end

  test "Antwort-Treffer im Stack springt per blade-link zum Anker der offenen Card" do
    with_isolated_miolimos_base do
      r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: "Kaminkehrer kommt", topics: [], contacts: [], tags: [])
      r.update_columns(title: nil, published_at: Time.current, parent_type: "Task", parent_id_int: @drin.id)
      get "/search", params: { q: "kaminkehrer", bereich: "stack", karten: "task:#{@drin.id}" }
      assert_select "a[data-blade-link-kind-value=task][data-blade-link-id-value=?][data-blade-link-anchor-value=?]",
                    @drin.id.to_s, "reply_#{r.uuid}"
      # #2889: auch ausserhalb des Stack-Bereichs haengt der Treffer die
      # Aufgabe an den Stack (statt /tasks/:id mit neuer Aufgabenliste) —
      # nur ohne Sprungmarke fuer die Hervorhebung.
      get "/search", params: { q: "kaminkehrer" }
      assert_select "a[data-controller=blade-link][data-blade-link-kind-value=task][data-blade-link-id-value=?][data-blade-link-anchor-value=?]",
                    @drin.id.to_s, "reply_#{r.uuid}"
      assert_empty css_select("a[data-such-karte]")
    end
  end

  test "das Suchformular hat die drei Bereichsfelder und die Tab-Aktion" do
    get "/tasks"
    assert_select "form[action='/search'] input[type=hidden][name=bereich][value=alles]"
    assert_select "form[action='/search'] input[type=hidden][name=projekt]"
    assert_select "form[action='/search'] input[type=hidden][name=karten]"
    assert_select "form[action='/search'] input[name=q][data-action*='keydown.tab->search#bereichWechseln']"
    assert_select "form[action='/search'] input[name=q][data-action*='keydown.shift+tab->search#bereichWechseln']"
  end
end
