require "test_helper"

# #2848 (aus immoOS #1742 übernommen): Anlegen aus der Card antwortet einem
# fetch mit JSON (der Stapel bleibt, die Card lädt nach); ohne JS bleibt die
# Weiterleitung.
class AnlegenInCard1742Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(password: "secretsecret")
    %w[Task Awaiting Topic Communication KnowledgeItem].each { |r| grant(@hans, r, %w[read create update]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @task = Task.create!(title: "Quelle 1742", creator: @hans, assignee: @hans)
    @topic = Topic.create!(name: "Eltern 1742", slug: "eltern-1742", creator: @hans)
  end

  test "Wartepunkt aus der Aufgabe: JSON für die Card, Weiterleitung ohne JS" do
    assert_difference -> { @task.awaitings.count }, 1 do
      post create_awaiting_task_path(@task), params: { description: "Antwort von X" }, as: :json
    end
    assert_response :success
    assert_equal [ "list:awaitings" ], response.parsed_body["aktualisieren"]

    post create_awaiting_task_path(@task), params: { description: "Noch einer" }
    assert_redirected_to awaiting_path(@task.awaitings.order(:id).last)
  end

  test "Unterthema aus dem Reiter: JSON ohne neue Card, Fehler als 422" do
    assert_difference -> { @topic.sub_topics.count }, 1 do
      post topics_path, params: { topic: { name: "Kind 1742", parent_topic_id: @topic.id } }, as: :json
    end
    assert_response :created
    assert_equal "Kind 1742", @topic.sub_topics.last.name

    post topics_path, params: { topic: { name: "", parent_topic_id: @topic.id } }, as: :json
    assert_response :unprocessable_entity
    assert response.parsed_body["error"].present?
  end
end
