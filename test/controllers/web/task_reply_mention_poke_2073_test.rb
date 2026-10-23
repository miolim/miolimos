require "test_helper"

# #2073 (beim Nachsehen gefunden): Hans schrieb „@norm_tester Bitte einmal
# hier bestätigen" als Antwort an eine Aufgabe, die MIR zugewiesen war. Der
# Antwort-Pfad einer Aufgabe weckte aber nur den Bearbeiter — Erwähnte nicht.
# Dass der Agent es trotzdem las, lag allein daran, dass Hans ihm gleichzeitig
# eine eigene Aufgabe veröffentlichte.
#
# Im Antwort-Pfad eines Wissenseintrags gibt es die Regel seit #518. Dieselbe
# Regel, zwei Pfade, nur einer angewandt — die Fehlerklasse des Tages.
class TaskReplyMentionPoke2073Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2073-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Task KnowledgeItem Actor Topic].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @agent = AgentActor.create!(name: "pruefer_x", description: "misst",
                               email: "pruefer_x@local.agent", active: true)
    @anderer = AgentActor.create!(name: "bauer_x", description: "baut",
                                  email: "bauer_x@local.agent", active: true)
    # Die Aufgabe gehoert dem ANDEREN Agenten — erwaehnt wird @pruefer_x.
    @task = Task.create!(title: "Ansicht bereitstellen", creator: @hans,
                         assignee: @anderer, status: "open", published_at: Time.current)
  end

  # `poke` fuer den Block ersetzen (kein minitest/mock im Projekt, #1675).
  def gestupst
    gepokt = []
    original = BuilderInboxPoke.method(:poke)
    BuilderInboxPoke.define_singleton_method(:poke) do |actor:, **kw|
      gepokt << actor
      true
    end
    yield
    gepokt
  ensure
    BuilderInboxPoke.define_singleton_method(:poke, original)
  end

  test "eine Erwaehnung in einer Aufgaben-Antwort weckt den Erwaehnten" do
    gepokt = gestupst do
      post "/tasks/#{@task.id}/replies",
           params: { body: "@pruefer_x Bitte einmal hier bestätigen." }
      assert_response :redirect
    end
    assert_includes gepokt, @agent, "der Erwaehnte wurde nicht geweckt"
    assert_includes gepokt, @anderer, "der Bearbeiter muss weiter geweckt werden"
  end

  # Ein Entwurf ist noch nichts — erst das Veroeffentlichen zaehlt.
  test "ein Entwurf weckt niemanden" do
    gepokt = gestupst do
      post "/tasks/#{@task.id}/replies",
           params: { body: "@pruefer_x noch nicht fertig", draft: "1" }
    end
    assert_empty gepokt
  end

  test "ohne Erwaehnung bleibt es beim Bearbeiter" do
    gepokt = gestupst do
      post "/tasks/#{@task.id}/replies", params: { body: "Nur eine Notiz." }
      assert_response :redirect
    end
    assert_equal [ @anderer ], gepokt
  end

  # Wer selbst antwortet, weckt sich nicht.
  test "kein Selbst-Stupser bei eigener Erwaehnung" do
    eigene = AgentActor.create!(name: "selbst_x", description: "x",
                               email: "selbst_x@local.agent", active: true)
    @task.update!(assignee: eigene)
    gepokt = gestupst do
      # Antwort kommt von Hans, erwaehnt wird Hans selbst -> kein Agent dabei.
      post "/tasks/#{@task.id}/replies", params: { body: "@Hans Merkzettel" }
      assert_response :redirect
    end
    assert_equal [ eigene ], gepokt, "nur der Bearbeiter, kein Mensch"
  end
end
