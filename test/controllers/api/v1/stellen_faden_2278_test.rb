require "test_helper"

# #2278 R3 (Hans: „Gern A, bitte."): Nebenfaden an einer markierten STELLE der
# Aufgabenbeschreibung oder einer Antwort. Eine Antwort trägt dafür
# `bezug_anker`; sie gehört NICHT in den Hauptstrom, sondern in den Faden unter
# dem Absatz mit der Markierung.
class Api::V1::StellenFaden2278Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-sf-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @agent = AgentActor.create!(name: "agent-#{SecureRandom.hex(3)}", description: "baut",
                                email: "a-#{SecureRandom.hex(3)}@t.local", active: true)
    @klartext = SecureRandom.hex(16)
    ApiToken.create!(actor: @hans, name: "test", token_digest: Actor.digest_api_token(@klartext))
    %w[Task KnowledgeItem].each do |res|
      Capability.create!(actor: @hans, resource_type: res, effect: "allow",
                         actions: %w[read create update delete])
    end
    @task = Task.create!(title: "Stellen", creator: @hans, assignee: @agent, status: :open,
                         description: "Erster Absatz.\n\nZweiter mit ==gelb|wichtiger Stelle==^ab12cd34 darin.\n")
  end

  def kopf = { "Authorization" => "Bearer #{@klartext}", "CONTENT_TYPE" => "application/json" }

  def kommentar!(params)
    post "/api/v1/tasks/#{@task.id}/comments", params: params.to_json, headers: kopf
    JSON.parse(response.body)
  end

  def gestupst
    gepokt = []
    original = BuilderInboxPoke.method(:poke)
    BuilderInboxPoke.define_singleton_method(:poke) { |actor:, **kw| gepokt << [actor, kw]; true }
    yield
    gepokt
  ensure
    BuilderInboxPoke.define_singleton_method(:poke, original)
  end

  test "an_stelle legt eine Antwort an der Stelle der Beschreibung an — nicht im Hauptstrom" do
    with_isolated_miolimos_base do
      kommentar!(body: "Hauptstrom")
      gepokt = gestupst { @stelle = kommentar!(body: "Was heißt das?", an_stelle: "ab12cd34") }
      assert_response :created
      assert_equal "ab12cd34", @stelle["data"]["an_stelle"]
      assert_nil @stelle["data"]["in_reply_to"]
      assert_equal [@agent], gepokt.map(&:first), "der Bearbeiter wird geweckt"
      assert_match(/markierten Stelle in Aufgabe ##{@task.id}/, gepokt.first.last[:note])

      assert_equal ["Hauptstrom"], KnowledgeItem.replies_for(@task).map { |r| r.body.strip }
      assert_equal ["Was heißt das?"], KnowledgeItem.replies_for(@task, anker: "ab12cd34").map { |r| r.body.strip }
      assert_equal({ "ab12cd34" => 1 }, KnowledgeItem.stellen_zahlen(@task, viewer: @hans))

      get "/api/v1/tasks/#{@task.id}", headers: kopf
      comments = JSON.parse(response.body)["comments"]
      assert_equal [nil, "ab12cd34"], comments.map { |c| c["an_stelle"] }
    end
  end

  test "eine Stelle, die es im Text nicht gibt, wird abgelehnt" do
    with_isolated_miolimos_base do
      assert_no_difference -> { KnowledgeItem.replies.count } do
        kommentar!(body: "x", an_stelle: "ffffffff")
      end
      assert_response :unprocessable_content
    end
  end

  test "Stelle in einer Antwort: in_reply_to + an_stelle" do
    with_isolated_miolimos_base do
      antwort = kommentar!(body: "Antwort mit ==rot|Satz==^0123abcd am Ende.")["data"]
      neu = kommentar!(body: "Frage zu dem Satz", in_reply_to: antwort["id"], an_stelle: "0123abcd")
      assert_response :created
      assert_equal [antwort["id"], "0123abcd"], [neu["data"]["in_reply_to"], neu["data"]["an_stelle"]]
      eltern = KnowledgeItem.find_by(uuid: antwort["id"])
      # Nicht im Nebenfaden der GANZEN Antwort, sondern an der Stelle.
      assert_equal({}, KnowledgeItem.nebenfaden_zahlen([eltern], viewer: @hans))
      assert_equal({ "0123abcd" => 1 }, KnowledgeItem.stellen_zahlen(eltern, viewer: @hans))
    end
  end
end
