require "test_helper"

# #2321 (Hans): Nebenfäden-Card — Endpunkt, Live-Liste, Knopf in der Card,
# Wiederaufbau beim Neuladen (?stack=faeden:…) und Sichtbarkeit.
class NebenfaedenCard2321Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(name: "Hans", password: "secretsecret")
    CapabilityDefaults.grant_full!(@hans)
    @task = create_task(creator: @hans, title: "Feed", status: :open, skip_default_assignee: true,
                        description: "Text mit ==gelb|der Stelle==^ab12cd34 darin.")
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  def antwort!(text, parent, anker: nil)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = parent.is_a?(Task) ? { parent_type: "Task", parent_id_int: parent.id } : { parent_type: "KnowledgeItem", parent_uuid: parent.uuid }
    r.update_columns(title: nil, published_at: Time.current, bezug_anker: anker, **sp)
    r
  end

  test "Card listet die Fäden, blendet inline aus und trägt die Sprung-Ziele" do
    with_isolated_miolimos_base do
      antwort!("Frage zur Stelle", @task, anker: "ab12cd34")
      a = antwort!("Hauptantwort", @task)
      antwort!("Rückfrage zur Antwort", a)

      get "/tasks/#{@task.id}/replies/feed"
      assert_response :success
      body = CGI.unescapeHTML(@response.body)
      assert_includes body, %(data-uuid="faeden:task-#{@task.id}")
      assert_includes body, %([data-uuid="task:#{@task.id}"] .stellen-faden:not([data-frisch]))
      assert_includes body, %(data-feed-ziel="task-#{@task.id}_ab12cd34")
      assert_includes body, %(data-feed-dom="[id="ab12cd34"]")
      assert_includes body, %(data-feed-ziel="nf_#{a.uuid}")
      assert_includes body, %(data-feed-dom="#reply_#{a.uuid}")
      assert_includes body, I18n.t("shared.reply.stellen_faden_zu", zitat: "der Stelle")
      # #2321 R1: Jeder Faden trägt das Ortungs-Icon — Stelle wie Antwort.
      assert_match %r{data-ui-icon="nebenfaden_zur_stelle" data-action="click->nebenfaden#zurStelle"}, body
      assert_includes body, "click->nebenfaden-feed#zurQuelle"
      assert_not_includes body, ">↳</a>", "im Feed kein loses ↳ mehr"
    end
  end

  test "als Frame-Anfrage nur die Liste (Live-Nachladen)" do
    with_isolated_miolimos_base do
      antwort!("Frage zur Stelle", @task, anker: "ab12cd34")
      get "/tasks/#{@task.id}/replies/feed", headers: { "Turbo-Frame" => "nebenfaeden_feed_task-#{@task.id}" }
      assert_response :success
      assert_includes @response.body, %(<turbo-frame id="nebenfaeden_feed_task-#{@task.id}")
      assert_not_includes @response.body, "<article"
    end
  end

  test "Knopf in der Aufgaben-Card nur mit Fäden; Marke an der Markierung" do
    with_isolated_miolimos_base do
      get "/tasks/#{@task.id}/card"
      assert_not_includes CGI.unescapeHTML(@response.body), "blade-link-kind-value=\"nebenfaeden\""

      antwort!("Frage zur Stelle", @task, anker: "ab12cd34")
      get "/tasks/#{@task.id}/card"
      body = CGI.unescapeHTML(@response.body)
      assert_includes body, %(data-blade-link-kind-value="nebenfaeden")
      assert_includes body, %(data-blade-link-id-value="task-#{@task.id}")
      assert_match %r{<sup class="faden-marke"[^>]*data-faden-ziel="task-#{@task.id}_ab12cd34"[^>]*>↳1</sup>}, body
    end
  end

  test "Wissenseintrag: Endpunkt und Card-Knopf" do
    with_isolated_miolimos_base do
      ki = FileProxy.create(actor: @hans, title: "Notiz", item_type: :note, content: "Inhalt", topics: [], contacts: [], tags: [])
      a = antwort!("Antwort an der Notiz", ki)
      antwort!("Nebenfaden", a)
      get "/knowledge_items/#{ki.uuid}/replies/feed"
      assert_response :success
      assert_includes @response.body, %(data-uuid="faeden:#{ki.uuid}")
      assert_includes @response.body, %(data-feed-ziel="nf_#{a.uuid}")
    end
  end

  test "Stapel-Neuladen kennt die Card" do
    with_isolated_miolimos_base do
      antwort!("Frage zur Stelle", @task, anker: "ab12cd34")
      get "/tasks?stack=task:#{@task.id},faeden:task-#{@task.id}"
      assert_response :success
      assert_includes @response.body, %(data-uuid="faeden:task-#{@task.id}")
    end
  end

  # Testregel aus #2164: Ein member sieht nichts, was er nicht angelegt hat.
  test "member ohne Sicht auf die Aufgabe bekommt weder Endpunkt noch Stapel-Card" do
    with_isolated_miolimos_base do
      antwort!("Frage zur Stelle", @task, anker: "ab12cd34")
      mia = create_human(name: "Mia", password: "secretsecret", role: :member)
      CapabilityDefaults.grant_full!(mia)
      refute @task.visible_to?(mia), "Vorbedingung"
      delete "/logout"
      post "/login", params: { email: mia.email, password: "secretsecret" }

      get "/tasks/#{@task.id}/replies/feed"
      assert_response :not_found

      begin
        Current.actor = mia
        assert_empty BladeStackLoader.parse("faeden:task-#{@task.id},faeden:task-999999")
      ensure
        Current.actor = nil
      end
    end
  end
end
