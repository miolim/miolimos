require "test_helper"

# #2061: Beim Einrichten von norm_tester gemessen — eine über
# `POST /api/v1/tasks` angelegte Aufgabe stupste den zugewiesenen Agenten
# NICHT an (`pending_trigger` blieb false, in seiner Sitzung landete
# nichts). Die Regel stand nur im Web-Pfad. Agenten legen einander
# Aufgaben aber über die API an, nicht über die Web-UI — eine so
# zugewiesene Aufgabe blieb also liegen.
#
# Diese Tests halten die Regel an BEIDEN Pfaden fest, weil genau ihre
# Doppelung der Grund für die Lücke war.
class Api::V1::TasksPokeAssigneeTest < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-poke-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @agent = AgentActor.create!(name: "agent-#{SecureRandom.hex(3)}", description: "baut",
                                email: "a-#{SecureRandom.hex(3)}@t.local", active: true)
    @klartext = SecureRandom.hex(16)
    ApiToken.create!(actor: @hans, name: "test", token_digest: Actor.digest_api_token(@klartext))
    %w[Task KnowledgeItem].each do |res|
      Capability.create!(actor: @hans, resource_type: res, effect: "allow",
                         actions: %w[read create update delete])
    end
  end

  def kopf
    { "Authorization" => "Bearer #{@klartext}", "CONTENT_TYPE" => "application/json" }
  end

  # `poke` für den Block ersetzen (kein minitest/mock im Projekt, #1675) —
  # sonst schreibt der Test echte send-keys in eine tmux-Sitzung.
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

  test "POST /tasks stupst den zugewiesenen Agenten an" do
    gepokt = gestupst do
      post "/api/v1/tasks", params: { title: "Messen", assignee_id: @agent.id }.to_json,
           headers: kopf
      assert_response :created
    end
    assert_equal [@agent], gepokt.map(&:first)
  end

  test "ohne Agenten als Bearbeiter wird niemand gestupst" do
    gepokt = gestupst do
      post "/api/v1/tasks", params: { title: "Fuer Hans", assignee_id: @hans.id }.to_json,
           headers: kopf
      assert_response :created
    end
    assert_empty gepokt
  end

  # Sonst stupst sich ein Agent beim Anlegen seiner eigenen Aufgabe selbst an
  # — eine Endlosschleife aus Arbeit und Weckruf.
  test "kein Selbst-Stupser" do
    Capability.create!(actor: @agent, resource_type: "Task", effect: "allow",
                       actions: %w[read create update delete])
    eigen = SecureRandom.hex(16)
    ApiToken.create!(actor: @agent, name: "t", token_digest: Actor.digest_api_token(eigen))
    gepokt = gestupst do
      post "/api/v1/tasks", params: { title: "Merkzettel", assignee_id: @agent.id }.to_json,
           headers: { "Authorization" => "Bearer #{eigen}", "CONTENT_TYPE" => "application/json" }
      assert_response :created
    end
    assert_empty gepokt
  end

  test "Umhaengen auf einen Agenten stupst ihn an" do
    t = Task.create!(title: "Erst bei Hans", creator: @hans, assignee: @hans, status: :open)
    gepokt = gestupst do
      patch "/api/v1/tasks/#{t.id}", params: { assignee_id: @agent.id }.to_json, headers: kopf
      assert_response :success
    end
    assert_equal [@agent], gepokt.map(&:first)
  end

  # Der WIP-Marker und das Erledigt-Setzen laufen beide über PATCH. Würden
  # die stupsen, weckte sich jeder Agent bei jedem eigenen Arbeitsschritt.
  test "PATCH ohne Bearbeiterwechsel stupst nicht" do
    t = Task.create!(title: "Laeuft", creator: @hans, assignee: @agent, status: :open)
    gepokt = gestupst do
      patch "/api/v1/tasks/#{t.id}", params: { status: "done" }.to_json, headers: kopf
      assert_response :success
    end
    assert_empty gepokt
  end

  # #2061: Hans hat zwei Agenten abgeschaltet, die noch offene Aufgaben
  # hatten. Eine Antwort darauf hätte in deren gelöschte Sitzungen getippt —
  # der Antwort-Pfad prüfte `active?` nicht. Jetzt geht auch er über
  # poke_assignee, also über dieselbe Regel.
  test "poke_assignee ist die eine Regel: abgeschaltet, fremd, oder selbst" do
    t = Task.create!(title: "Antwort", creator: @hans, assignee: @agent, status: :open)
    gepokt = gestupst { BuilderInboxPoke.poke_assignee(t, except: @hans) }
    assert_equal [@agent], gepokt.map(&:first)

    @agent.update!(active: false)
    assert_empty gestupst { BuilderInboxPoke.poke_assignee(t, except: @hans) }

    @agent.update!(active: true)
    assert_empty gestupst { BuilderInboxPoke.poke_assignee(t, except: @agent) },
                 "kein Selbst-Stupser"
    t.update!(assignee: @hans)
    assert_empty gestupst { BuilderInboxPoke.poke_assignee(t, except: nil) },
                 "Mensch als Bearbeiter"
  end

  # #2083: Der API-Kommentarpfad stupste niemanden an - und er ist der Weg,
  # ueber den Agenten einander antworten. Gemerkt, als eine Maszaenderung an
  # einen Agenten geschrieben wurde und im Poke-Protokoll keine Zeile an ihn
  # stand. Fuenfte Stelle derselben Fehlerklasse an einem Tag.
  test "ein Kommentar ueber die API weckt den Bearbeiter" do
    t = Task.create!(title: "Auftrag", creator: @hans, assignee: @agent, status: :open)
    gepokt = gestupst do
      post "/api/v1/tasks/#{t.id}/comments",
           params: { body: "Nachtrag zum Auftrag." }.to_json, headers: kopf
      assert_response :created
    end
    assert_equal [ @agent ], gepokt.map(&:first)
  end

  test "ein Kommentar ueber die API weckt auch Erwaehnte" do
    t = Task.create!(title: "Auftrag", creator: @hans, assignee: @hans, status: :open)
    gepokt = gestupst do
      post "/api/v1/tasks/#{t.id}/comments",
           params: { body: "@#{@agent.name} bitte lesen." }.to_json, headers: kopf
      assert_response :created
    end
    assert_includes gepokt.map(&:first), @agent
  end

  # Ein Agent, der selbst kommentiert, darf sich nicht selbst wecken - sonst
  # weckt jede eigene Antwort den naechsten Lauf.
  test "kein Selbst-Stupser beim eigenen API-Kommentar" do
    %w[Task KnowledgeItem].each do |res|
      Capability.create!(actor: @agent, resource_type: res, effect: "allow",
                         actions: %w[read create update delete])
    end
    eigen = SecureRandom.hex(16)
    ApiToken.create!(actor: @agent, name: "t", token_digest: Actor.digest_api_token(eigen))
    # #2613: an Agenten startet eine Aufgabe als Entwurf, den sieht nur Hans.
    t = Task.create!(title: "Eigenes", creator: @hans, assignee: @agent, status: :open, published_at: Time.current)
    gepokt = gestupst do
      post "/api/v1/tasks/#{t.id}/comments", params: { body: "Zwischenstand." }.to_json,
           headers: { "Authorization" => "Bearer #{eigen}", "CONTENT_TYPE" => "application/json" }
      assert_response :created
    end
    assert_empty gepokt
  end

  test "ein abgeschalteter Agent wird nicht gestupst" do
    @agent.update!(active: false)
    gepokt = gestupst do
      post "/api/v1/tasks", params: { title: "Ins Leere", assignee_id: @agent.id }.to_json,
           headers: kopf
      assert_response :created
    end
    assert_empty gepokt
  end
end
