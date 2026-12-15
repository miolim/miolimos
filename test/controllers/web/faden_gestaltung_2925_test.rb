require "test_helper"

# #2925 (Hans): Antworten in einem Faden stehen ohne Aufzählungspunkt an der
# Fadenlinie; die Personen-Icons halten Abstand zum grauen Kopf.
# Ein Faden an einer markierten Stelle liegt im Markdown-Text der Antwort,
# dort hängt `.markdown-body ul` an jeder Liste Punkte und Einzug an. Die
# Antwortliste trägt deshalb eine eigene Klasse, die das CSS zurücknimmt.
class FadenGestaltung2925Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(name: "Hans", password: "secretsecret")
    CapabilityDefaults.grant_full!(@hans)
    @task = create_task(creator: @hans, title: "Gestaltung", status: :open, skip_default_assignee: true)
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  def antwort!(text, parent, anker: nil)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = parent.is_a?(Task) ? { parent_type: "Task", parent_id_int: parent.id } : { parent_type: "KnowledgeItem", parent_uuid: parent.uuid }
    r.update_columns(title: nil, published_at: Time.current, bezug_anker: anker, **sp)
    r
  end

  test "Faden an einer Stelle einer Antwort: Liste ohne Aufzählung, Kopf mit Innenabstand" do
    with_isolated_miolimos_base do
      wurzel = antwort!("Text mit ==gelb|der Stelle==^cd34ef56 darin.", @task)
      antwort!("Frage zur Stelle", wurzel, anker: "cd34ef56")

      get "/knowledge_items/#{wurzel.uuid}/replies/faden", params: { anker: "cd34ef56" }
      assert_response :success
      assert_match %r{<ul id="[^"]+"\s+class="antworten-liste }, @response.body
      assert_includes @response.body, "antwort-kopf flex gap-3 py-2 px-1.5"

      css = File.read(Rails.root.join("app/assets/tailwind/application.css"))
      assert_match(/\.markdown-body ul\.antworten-liste \{ list-style: none; padding-left: 0;/, css)
    end
  end

  test "Faden-Kopf und Inhalt: Kopf eingerückt, Antworten stoßen an die Linie" do
    with_isolated_miolimos_base do
      wurzel = antwort!("Text mit ==gelb|der Stelle==^cd34ef56 darin.", @task)
      antwort!("Frage zur Stelle", wurzel, anker: "cd34ef56")
      get "/tasks/#{@task.id}/card"
      assert_response :success
      body = @response.body
      assert_includes body, "faden-kopf flex items-center gap-1 min-w-0 py-1 px-1.5"
      assert_includes body, %(mt-1 border-l-2 border-amber-200")
    end
  end
end
