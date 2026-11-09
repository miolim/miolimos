require "test_helper"

# #2295 (Testaudit, Block a): zwei gemessene Rechte-Lücken.
#   A1  Rechnungspositionen wurden ohne Blick auf die Rechnung geladen —
#       ein Mitglied ohne Sicht auf die Rechnung löschte Positionen (303).
#   A2  Antworten trugen ihre Sichtbarkeit als Themen-Momentaufnahme: Nach dem
#       Umhängen der Aufgabe las ein Mitglied des alten Themas den Nebenfaden
#       (200) und schrieb hinein (302); unter Agenten-Antworten ohne Themen
#       bekam ein Mitglied dagegen 403. Jetzt zählt die Gesprächswurzel.
class Rechte2295Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(name: "Hans Admin", password: "secretsecret")
    @mia  = create_human(name: "Mia Member", role: :member, password: "secretsecret")
    [@hans, @mia].each { |u| CapabilityDefaults.grant_full!(u) }
    @agent = AgentActor.create!(name: "Bot-#{SecureRandom.hex(3)}", email: "b-#{SecureRandom.hex(3)}@t.local",
                                active: true, description: "x")
    grant(@agent, "KnowledgeItem", %w[create])
  end

  def login!(user)
    post "/login", params: { email: user.email, password: "secretsecret" }
    assert_response :redirect
  end

  def antwort!(actor, text, parent, topics: [])
    r = FileProxy.create(actor: actor, title: "R", item_type: :reply, content: text, topics: topics, contacts: [], tags: [])
    sp = parent.is_a?(Task) ? { parent_type: "Task", parent_id_int: parent.id } : { parent_type: "KnowledgeItem", parent_uuid: parent.uuid }
    r.update_columns(title: nil, published_at: Time.current, **sp)
    r
  end

  # ── A1 ────────────────────────────────────────────────────────────────────

  test "A1: Position einer unsichtbaren Rechnung laesst sich nicht loeschen oder aendern" do
    with_isolated_miolimos_base do
      inv  = Invoice.create!(kind: :rechnung)
      line = inv.invoice_lines.create!(description: "Beratung", quantity: 2, unit_price: 100, tax_rate: 19)
      zeit = TimeEntry.create!(actor: @hans, started_at: 2.hours.ago, ended_at: 1.hour.ago,
                               billable: true, status: "finished", invoice_line_id: line.id)
      login!(@mia)
      get "/invoices/#{inv.id}"
      assert_response :not_found, "Vorbedingung: Mia sieht die Rechnung nicht"

      delete "/invoice_lines/#{line.id}"
      assert_response :not_found
      assert InvoiceLine.exists?(line.id), "Position bleibt"
      assert_equal line.id, zeit.reload.invoice_line_id, "Zeit bleibt abgerechnet — keine Doppelabrechnung"

      patch "/invoice_lines/#{line.id}", params: { description: "gekapert" }
      assert_response :not_found
      assert_equal "Beratung", line.reload.description

      post "/invoice_lines/#{line.id}/unassign_time", params: { time_entry_id: zeit.id }
      assert_response :not_found
      assert_equal line.id, zeit.reload.invoice_line_id
    end
  end

  # ── A2 ────────────────────────────────────────────────────────────────────

  test "A2: Antwort folgt der Wurzel, nicht ihrer Themen-Momentaufnahme" do
    with_isolated_miolimos_base do
      a = create_topic(creator: @hans, name: "Alt", slug: "alt-#{SecureRandom.hex(3)}")
      b = create_topic(creator: @hans, name: "Neu", slug: "neu-#{SecureRandom.hex(3)}")
      TopicMembership.create!(topic: a, actor: @mia, role: :editor)
      task = create_task(creator: @hans, title: "Wandert", status: :open, skip_default_assignee: true)
      TaskTopic.create!(task: task, topic: a, position: 1)
      antwort = antwort!(@hans, "Antwort mit Momentaufnahme A", task, topics: [a.slug])
      assert_equal [a.slug], antwort.topics.pluck(:slug), "Vorbedingung: Antwort trägt Thema A"

      # Aufgabe nach B umhängen — Mia ist in B nicht Mitglied.
      TaskTopic.where(task: task).delete_all
      TaskTopic.create!(task: task, topic: b, position: 1)

      login!(@mia)
      get "/tasks/#{task.id}"
      assert_response :not_found, "Vorbedingung: Mia sieht die Aufgabe nicht mehr"
      get "/knowledge_items/#{antwort.uuid}/replies/faden"
      assert_response :not_found, "Nebenfaden der alten Antwort darf nicht lesbar sein"
      get "/knowledge_items/#{antwort.uuid}"
      assert_response :not_found
      assert_no_difference -> { KnowledgeItem.unscoped.replies.count } do
        post "/knowledge_items/#{antwort.uuid}/replies", params: { body: "Mia war hier" }
      end
      assert_response :not_found
    end
  end

  test "A2: Mitglied antwortet unter einer Agenten-Antwort ohne Themen" do
    with_isolated_miolimos_base do
      thema = create_topic(creator: @hans, name: "Team", slug: "team-#{SecureRandom.hex(3)}")
      TopicMembership.create!(topic: thema, actor: @mia, role: :editor)
      task = create_task(creator: @hans, title: "Gemeinsam", status: :open, skip_default_assignee: true)
      TaskTopic.create!(task: task, topic: thema, position: 1)
      agent_reply = antwort!(@agent, "Agent sagt", task)
      assert_equal 0, agent_reply.topics.count, "Vorbedingung: Agenten-Antwort ohne Themen"

      login!(@mia)
      get "/knowledge_items/#{agent_reply.uuid}/replies/faden"
      assert_response :success
      assert_difference -> { KnowledgeItem.unscoped.replies.count }, 1 do
        post "/knowledge_items/#{agent_reply.uuid}/replies", params: { body: "Nebenfrage von Mia" }
      end
      assert_response :redirect
      neu = KnowledgeItem.replies.order(:created_at).last
      assert_equal agent_reply.uuid, neu.parent_uuid
      assert_equal task, neu.faden_aufgabe
    end
  end

  test "A2: Betrachter sortiert nicht um und setzt keine Abschnitte" do
    with_isolated_miolimos_base do
      thema = create_topic(creator: @hans, name: "Lesesaal", slug: "lese-#{SecureRandom.hex(3)}")
      TopicMembership.create!(topic: thema, actor: @mia, role: :viewer)
      task = create_task(creator: @hans, title: "Nur lesen", status: :open, skip_default_assignee: true)
      TaskTopic.create!(task: task, topic: thema, position: 1)
      a = antwort!(@hans, "Erste", task); b = antwort!(@hans, "Zweite", task)

      login!(@mia)
      get "/tasks/#{task.id}/replies"
      assert_response :success, "Vorbedingung: Betrachter liest"
      patch "/tasks/#{task.id}/replies/#{b.uuid}/verschieben", params: { ziel: a.uuid }
      assert_response :forbidden
      assert_equal "Task", b.reload.parent_type
      patch "/tasks/#{task.id}/replies/#{b.uuid}/abschnitt", params: { titel: "Kapitel" }
      assert_response :forbidden
      assert_nil b.reload.abschnitt_titel
      post "/tasks/#{task.id}/replies/faden_befoerdern", params: { eltern: a.uuid }
      assert_response :forbidden
      post "/tasks/#{task.id}/replies/faden_zurueckholen", params: { eltern: a.uuid }
      assert_response :forbidden
    end
  end
end
