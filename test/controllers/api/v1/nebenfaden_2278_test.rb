require "test_helper"

# #2278 (Hans): Nebenfäden in Aufgaben-Gesprächen. Eine Antwort kann Antworten
# haben. Bisher: Die Aufgaben-Ansicht zeigte sie nicht, die API lieferte sie
# nicht, und der Bearbeiter wurde nicht geweckt — 92 Agenten-Antworten lagen so
# unsichtbar in den Daten. Diese Tests halten fest:
#   - POST /tasks/:id/comments mit in_reply_to legt eine Antwort im Nebenfaden an,
#   - GET /tasks/:id liefert Hauptstrom UND Nebenfäden nach Zeit, mit in_reply_to,
#   - eine Antwort im Nebenfaden weckt den Bearbeiter der Aufgabe — egal über
#     welchen Pfad sie entsteht (auch den alten KI-Antwortpfad).
class Api::V1::Nebenfaden2278Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-nf-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @agent = AgentActor.create!(name: "agent-#{SecureRandom.hex(3)}", description: "baut",
                                email: "a-#{SecureRandom.hex(3)}@t.local", active: true)
    @klartext = SecureRandom.hex(16)
    ApiToken.create!(actor: @hans, name: "test", token_digest: Actor.digest_api_token(@klartext))
    %w[Task KnowledgeItem].each do |res|
      Capability.create!(actor: @hans, resource_type: res, effect: "allow",
                         actions: %w[read create update delete])
    end
    @task = Task.create!(title: "Gespräch", creator: @hans, assignee: @agent, status: :open)
  end

  def kopf
    { "Authorization" => "Bearer #{@klartext}", "CONTENT_TYPE" => "application/json" }
  end

  def gestupst
    gepokt = []
    original = BuilderInboxPoke.method(:poke)
    BuilderInboxPoke.define_singleton_method(:poke) do |actor:, **kw|
      gepokt << [actor, kw]
      true
    end
    yield
    gepokt
  ensure
    BuilderInboxPoke.define_singleton_method(:poke, original)
  end

  def kommentar!(body, in_reply_to: nil)
    post "/api/v1/tasks/#{@task.id}/comments",
         params: { body: body, in_reply_to: in_reply_to }.compact.to_json, headers: kopf
    JSON.parse(response.body)
  end

  test "in_reply_to legt eine Antwort im Nebenfaden an, GET liefert alles nach Zeit" do
    haupt = nil
    with_isolated_miolimos_base do
      haupt = kommentar!("Hauptfrage")["data"]
      neben = kommentar!("Nebenfrage dazu", in_reply_to: haupt["id"])
      assert_response :created
      assert_equal haupt["id"], neben["data"]["in_reply_to"]
      assert_equal @task.id,    neben["data"]["task_id"]
      tiefer = kommentar!("Antwort auf die Nebenfrage", in_reply_to: neben["data"]["id"])
      assert_response :created

      reply = KnowledgeItem.find_by(uuid: neben["data"]["id"])
      assert_equal "KnowledgeItem", reply.parent_type
      assert_equal @task, reply.faden_aufgabe
      assert_equal @task, KnowledgeItem.find_by(uuid: tiefer["data"]["id"]).faden_aufgabe

      get "/api/v1/tasks/#{@task.id}", headers: kopf
      comments = JSON.parse(response.body)["comments"]
      assert_equal ["Hauptfrage", "Nebenfrage dazu", "Antwort auf die Nebenfrage"], comments.map { |c| c["body"].strip }
      assert_equal [nil, haupt["id"], neben["data"]["id"]], comments.map { |c| c["in_reply_to"] }
      assert(comments.all? { |c| c["task_id"] == @task.id })
    end
  end

  test "in_reply_to aus einem fremden Gespräch wird abgelehnt" do
    with_isolated_miolimos_base do
      andere = Task.create!(title: "Anderes", creator: @hans, status: :open)
      post "/api/v1/tasks/#{andere.id}/comments", params: { body: "x" }.to_json, headers: kopf
      fremd = JSON.parse(response.body)["data"]["id"]
      assert_no_difference -> { KnowledgeItem.replies.count } do
        kommentar!("darf nicht", in_reply_to: fremd)
      end
      assert_response :unprocessable_content
    end
  end

  test "Antwort im Nebenfaden weckt den Bearbeiter — ueber die Aufgaben-API" do
    with_isolated_miolimos_base do
      haupt = kommentar!("Hauptfrage")["data"]
      gepokt = gestupst { kommentar!("Nebenfrage", in_reply_to: haupt["id"]) }
      assert_equal [@agent], gepokt.map(&:first)
      assert_match(/Nebenfaden von Aufgabe ##{@task.id}/, gepokt.first.last[:note])
    end
  end

  test "Antwort im Nebenfaden weckt den Bearbeiter — auch ueber den alten KI-Antwortpfad" do
    with_isolated_miolimos_base do
      haupt = kommentar!("Hauptfrage")["data"]
      gepokt = gestupst do
        post "/api/v1/knowledge_items/#{haupt['id']}/replies",
             params: { body: "so entstanden die 92" }.to_json, headers: kopf
        assert_response :created
      end
      assert_equal [@agent], gepokt.map(&:first),
                   "vorher weckte dieser Pfad nur Erwähnte — der Bearbeiter erfuhr nichts"
    end
  end

  test "nebenfaden_zahlen zaehlt je Antwort, fremde Entwuerfe nicht" do
    with_isolated_miolimos_base do
      haupt = KnowledgeItem.find_by(uuid: kommentar!("Hauptfrage")["data"]["id"])
      kommentar!("eins", in_reply_to: haupt.uuid)
      kommentar!("zwei", in_reply_to: haupt.uuid)
      entwurf = FileProxy.create(actor: @hans, title: "E", item_type: :reply, content: "Entwurf")
      entwurf.update_columns(title: nil, parent_type: "KnowledgeItem", parent_uuid: haupt.uuid, published_at: nil)

      assert_equal({ haupt.uuid => 3 }, KnowledgeItem.nebenfaden_zahlen([haupt], viewer: @hans))
      assert_equal({ haupt.uuid => 2 }, KnowledgeItem.nebenfaden_zahlen([haupt], viewer: @agent))
      assert_equal({}, KnowledgeItem.nebenfaden_zahlen([], viewer: @hans))
    end
  end
end
