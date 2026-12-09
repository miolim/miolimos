require "test_helper"

# #2842 (aus immoOS #2390 übernommen; Hans: „Im Moment startet der Stack mit
# der Aufgaben-Liste, wenn ich in der ‚Zuletzt geöffnet'-Liste eine Aufgabe
# anklicke. Stattdessen soll er direkt mit der Aufgabe starten.")
class ZuletztAufgabe2390Test < ActionDispatch::IntegrationTest
  include ApplicationHelper

  setup do
    @hans = create_human(password: "secretsecret")
    %w[Task Topic KnowledgeItem Actor].each { |res| grant(@hans, res, %w[read update]) }
    @task = Task.create!(title: "Zuletzt 2390", creator: @hans, assignee: @hans)
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  test "die Zuletzt-Adresse einer Aufgabe startet den Stapel mit der Aufgabe, ohne Liste" do
    pfad = sidebar_recent_ziel(@task)[:pfad]
    assert_includes pfad, "stack=task%3A#{@task.id}"

    get pfad
    assert_response :success
    assert_includes response.body, %(data-uuid="task:#{@task.id}")
    assert_not_includes response.body, %(data-uuid="list:tasks")
  end
end
