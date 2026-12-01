require "test_helper"

# #2613 (Hans): „Entwurf — Assignee sieht noch nichts“ stimmte nicht. Ein
# Entwurf gehört allein seinem Ersteller: weder Assignee (Mensch oder Agent)
# noch andere Admins sehen ihn, im Web wie über die API — Liste UND Einzelabruf.
class TaskEntwurf2613Test < ActionDispatch::IntegrationTest
  setup do
    @hans   = create_human(password: "secretsecret")
    @mensch = create_human(name: "Mitarbeiterin", password: "secretsecret")   # auch admin
    @agent  = create_agent
    [@hans, @mensch, @agent].each { |a| grant(a, "Task", %w[read create update delete]) }
    @entwurf = Task.create!(title: "Noch geheim", creator: @hans, assignee: @agent, status: :open)
    @mensch_entwurf = Task.create!(title: "Auch geheim", creator: @hans, assignee: @mensch, status: :open,
                                   published_at: nil)
    @mensch_entwurf.update_column(:published_at, nil)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  test "Vorbedingung: Aufgaben an Agenten starten als Entwurf" do
    assert @entwurf.draft?
    assert @mensch_entwurf.draft?
  end

  test "Sichtbarkeit: nur der Ersteller, auch für Admins und Agenten" do
    assert_includes Task.visible_to(@hans), @entwurf
    refute_includes Task.visible_to(@agent), @entwurf
    refute_includes Task.visible_to(@mensch), @mensch_entwurf
    assert @entwurf.visible_to?(@hans)
    refute @entwurf.visible_to?(@agent)
    refute @mensch_entwurf.visible_to?(@mensch)

    @entwurf.publish! if @entwurf.respond_to?(:publish!)
    @entwurf.update!(published_at: Time.current) if @entwurf.reload.draft?
    assert_includes Task.visible_to(@agent), @entwurf
    assert @entwurf.visible_to?(@agent)
  end

  test "API: Einzelabruf, Ändern und Kommentieren eines fremden Entwurfs ergeben 404" do
    get "/api/v1/tasks/#{@entwurf.id}", headers: @headers
    assert_response :not_found
    patch "/api/v1/tasks/#{@entwurf.id}", params: { wip_actor_id: @agent.id }, headers: @headers
    assert_response :not_found
    assert_nil @entwurf.reload.wip_actor_id
    post "/api/v1/tasks/#{@entwurf.id}/comments", params: { body: "Was soll hier rein?" }, headers: @headers
    assert_response :not_found
    assert_empty @entwurf.replies

    @entwurf.update!(published_at: Time.current)
    get "/api/v1/tasks/#{@entwurf.id}", headers: @headers
    assert_response :success
  end

  test "Web: die Assignee sieht den Entwurf weder in der Liste noch als Card" do
    post "/login", params: { email: @mensch.email, password: "secretsecret" }
    get "/tasks/#{@mensch_entwurf.id}"
    assert_response :not_found
    get "/tasks"
    assert_response :success
    refute_includes response.body, "Auch geheim"
    delete "/logout" rescue nil
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    get "/tasks/#{@mensch_entwurf.id}"
    assert_includes [200, 302], response.status, "der Ersteller kommt an seinen Entwurf"
  end
end
