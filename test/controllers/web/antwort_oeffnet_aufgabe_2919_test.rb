require "test_helper"

# #2919 (Hans): Antwortet ein Mensch auf eine erledigte Aufgabe, ist sie
# wieder offen — mit Meldung und Rückgängig wie beim Haken. Agenten-Antworten
# (Nachträge nach dem Schließen) lassen den Status stehen. Entwürfe zählen
# erst beim Veröffentlichen; Antworten im Nebenfaden zählen mit.
class AntwortOeffnetAufgabe2919Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2919-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    grant(@hans, "Task", %w[read create update delete])
    grant(@hans, "KnowledgeItem", %w[read create update delete])
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @task = Task.create!(title: "Erledigt", creator: @hans, assignee: @hans, status: :done, completed_at: 1.hour.ago)
  end

  def antworten(**extra)
    post "/tasks/#{@task.id}/replies", params: { body: "Doch noch was" }.merge(extra), as: :turbo_stream
    assert_response :success
  end

  test "Antwort eines Menschen öffnet wieder, mit Meldung und Rückgängig" do
    with_isolated_miolimos_base do
      antworten
      @task.reload
      assert @task.open?
      assert_nil @task.completed_at
      assert_includes response.body, "Aufgabe wieder offen"
      assert_includes response.body, "/tasks/#{@task.id}/toggle_done"
    end
  end

  test "Antwort auf eine offene Aufgabe: keine Meldung" do
    with_isolated_miolimos_base do
      @task.update!(status: :open, completed_at: nil)
      antworten
      assert @task.reload.open?
      assert_not_includes response.body, "Aufgabe wieder offen"
    end
  end

  test "Entwurf öffnet nicht, sein Veröffentlichen schon" do
    with_isolated_miolimos_base do
      antworten(draft: true)
      assert @task.reload.done?, "Entwurf lässt die Aufgabe erledigt"
      entwurf = KnowledgeItem.replies.where(parent_type: "Task", parent_id_int: @task.id).last
      patch "/tasks/#{@task.id}/replies/#{entwurf.uuid}", params: { publish: "1" }, as: :turbo_stream
      assert @task.reload.open?
      assert_includes response.body, "Aufgabe wieder offen"
    end
  end

  test "Antwort im Nebenfaden öffnet die Aufgabe; Agenten-Antwort nicht" do
    with_isolated_miolimos_base do
      wurzel = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: "Wurzel")
      wurzel.update!(title: nil, parent_type: "Task", parent_id_int: @task.id, published_at: Time.current)
      agent = AgentActor.create!(name: "bot-#{SecureRandom.hex(3)}", description: "t")

      nachtrag = FileProxy.create(actor: @hans, title: "N", item_type: :reply, content: "Deploy durch")
      nachtrag.update!(title: nil, parent_type: "KnowledgeItem", parent_uuid: wurzel.uuid, published_at: Time.current)
      BuilderInboxPoke.antwort_veroeffentlicht(nachtrag, by: agent)
      assert @task.reload.done?, "Nachtrag eines Agenten lässt erledigt"

      BuilderInboxPoke.antwort_veroeffentlicht(nachtrag, by: @hans)
      assert @task.reload.open?
    end
  end
end
