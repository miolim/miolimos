require "test_helper"

# #3020 (Hans): Der Antworten-Kopf ist einzeilig. Position, Datum und Wortzahl
# stehen hinter dem Autor und brechen nur bei schmaler Card in eine zweite
# Zeile um. Dafür liegen Name und Statuszeile im selben flex-wrap-Bereich,
# die Aktionen stehen daneben rechts.
class AntwortKopfEinzeilig3020Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(name: "Hans", password: "secretsecret")
    CapabilityDefaults.grant_full!(@hans)
    @task = create_task(creator: @hans, title: "Kopf", status: :open, skip_default_assignee: true)
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  test "Statuszeile liegt im selben Umbruch-Bereich wie der Autor" do
    with_isolated_miolimos_base do
      r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: "Eine Antwort", topics: [], contacts: [], tags: [])
      r.update_columns(title: nil, published_at: Time.current, parent_type: "Task", parent_id_int: @task.id)

      get "/tasks/#{@task.id}/card"
      assert_response :success
      kopf = @response.body[/class="antwort-kopf .*?data-antwort-status/m]
      assert kopf, "Statuszeile fehlt im Antwort-Kopf"
      bereich = kopf[/<div class="flex-1 min-w-0 flex flex-wrap[^"]*">(.*)\z/m, 1]
      assert bereich, "kein flex-wrap-Bereich vor der Statuszeile"
      assert_includes bereich, "Hans"
      assert_not_includes @response.body, "pl-[18px] text-[11px]"
    end
  end
end
