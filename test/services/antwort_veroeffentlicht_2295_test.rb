require "test_helper"

# #2295 (Testaudit, Block d): die eine Weck-Regel `antwort_veroeffentlicht`
# in allen Fällen — vorher ungetestet, und ihr Kommentar war falsch.
class AntwortVeroeffentlicht2295Test < ActiveSupport::TestCase
  setup do
    @hans  = create_human
    grant(@hans, "KnowledgeItem", %w[read create update])
    @agent = create_agent
    @task  = Task.create!(title: "Aufgabe", creator: @hans, assignee: @agent, status: :open)
  end

  def antwort!(text, parent, erwaehnt: [])
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = parent.is_a?(Task) ? { parent_type: "Task", parent_id_int: parent.id } : { parent_type: "KnowledgeItem", parent_uuid: parent.uuid }
    r.update_columns(title: nil, published_at: Time.current, **sp)
    erwaehnt.each { |a| ActorMention.find_or_create_by!(knowledge_item_uuid: r.uuid, actor_id: a.id) }
    r
  end

  # `poke` mitzählen statt tmux: [actor, note] je Aufruf.
  def gestupst
    gepokt = []
    original = BuilderInboxPoke.method(:poke)
    BuilderInboxPoke.define_singleton_method(:poke) { |actor:, **kw| gepokt << [actor, kw[:note]]; true }
    yield
    gepokt
  ensure
    BuilderInboxPoke.define_singleton_method(:poke, original)
  end

  test "Erwaehnter = Bearbeiter wird genau EINMAL geweckt" do
    with_isolated_miolimos_base do
      r = antwort!("@#{@agent.name} bitte", @task, erwaehnt: [@agent])
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r, by: @hans) }
      assert_equal [@agent], gepokt.map(&:first), "ein Weckruf, nicht zwei"
      assert_match(/Neue Antwort auf Aufgabe ##{@task.id}/, gepokt.first.last)
    end
  end

  test "Erwaehnter, der nicht Bearbeiter ist, wird zusaetzlich geweckt" do
    with_isolated_miolimos_base do
      anderer = create_agent
      r = antwort!("@#{anderer.name}", @task, erwaehnt: [anderer])
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r, by: @hans) }
      assert_equal [@agent, anderer].map(&:id).sort, gepokt.map { |a, _| a.id }.sort
      assert_match(/Erwähnung in einer Antwort auf Aufgabe/, gepokt.find { |a, _| a == anderer }.last)
    end
  end

  test "abgeschalteter Bearbeiter und abgeschalteter Erwaehnter bleiben still" do
    with_isolated_miolimos_base do
      @agent.update!(active: false)
      stiller = create_agent; stiller.update!(active: false)
      r = antwort!("@#{stiller.name}", @task, erwaehnt: [stiller])
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r, by: @hans) }
      assert_empty gepokt
    end
  end

  test "Notiz nennt Nebenfaden bzw. Stelle" do
    with_isolated_miolimos_base do
      haupt = antwort!("Haupt", @task)
      neben = antwort!("Neben", haupt)
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(neben, by: @hans) }
      assert_match(/im Nebenfaden von Aufgabe ##{@task.id}/, gepokt.first.last)
      stelle = antwort!("Stelle", @task); stelle.update_columns(bezug_anker: "ab12cd34")
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(stelle, by: @hans) }
      assert_match(/markierten Stelle in Aufgabe ##{@task.id}/, gepokt.first.last)
    end
  end

  test "Faden an einem Wissenseintrag: Notiz traegt dessen Titel, auch verschachtelt" do
    with_isolated_miolimos_base do
      ki = FileProxy.create(actor: @hans, title: "Entwurf Satzung", item_type: :note, content: "x", topics: [], contacts: [], tags: [])
      erste = antwort!("Erste", ki)
      zweite = antwort!("@#{@agent.name} siehst du das?", erste, erwaehnt: [@agent])
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(zweite, by: @hans) }
      assert_equal 1, gepokt.size
      assert_includes gepokt.first.last, "„Entwurf Satzung“"
    end
  end

  # 25.11.2026: Hans' Rückfrage auf den Beitrag eines Agenten, der weder
  # Bearbeiter noch erwähnt ist, muss diesen Agenten erreichen.
  def antwort_von!(actor, text, parent, vor:)
    r = antwort!(text, parent)
    r.update_columns(creator_id: actor.id, created_at: vor.ago)
    r
  end

  test "Mensch antwortet nach dem Beitrag eines fremden Agenten: der wird geweckt" do
    with_isolated_miolimos_base do
      gast = create_agent
      antwort_von!(gast, "Meine Einschätzung", @task, vor: 5.minutes)
      r = antwort!("Und Punkt 2?", @task)
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r, by: @hans) }
      assert_equal [@agent, gast].map(&:id).sort, gepokt.map { |a, _| a.id }.sort
      assert_match(/Antwort auf Deinen Beitrag in Aufgabe ##{@task.id}/, gepokt.find { |a, _| a == gast }.last)
    end
  end

  test "Gespraechspartner: nur der unmittelbar davor, nie doppelt, nie zwischen Agenten" do
    with_isolated_miolimos_base do
      gast = create_agent; frueher = create_agent
      antwort_von!(frueher, "Älter", @task, vor: 10.minutes)
      antwort_von!(gast, "Jünger", @task, vor: 5.minutes)
      r = antwort!("@#{gast.name} danke", @task, erwaehnt: [gast])
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r, by: @hans) }
      assert_equal [@agent, gast].map(&:id).sort, gepokt.map { |a, _| a.id }.sort, "erwähnt UND davor = ein Weckruf; der ältere bleibt still"

      antwort_von!(@agent, "Bearbeiter zuletzt", @task, vor: 1.minute)
      r2 = antwort!("ok", @task)
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r2, by: @hans) }
      assert_equal [@agent], gepokt.map(&:first), "Bearbeiter nicht zweimal"

      r3 = antwort!("Agent an Agent", @task); r3.update_columns(creator_id: frueher.id)
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(r3, by: frueher) }
      assert_equal [@agent], gepokt.map(&:first), "ein Agent weckt keinen Gesprächspartner"
    end
  end

  test "Nebenfaden ohne Vorgaenger: der Agent, unter dessen Beitrag geantwortet wird" do
    with_isolated_miolimos_base do
      gast = create_agent
      haupt = antwort_von!(gast, "Haupt", @task, vor: 5.minutes)
      neben = antwort!("dazu", haupt)
      gepokt = gestupst { BuilderInboxPoke.antwort_veroeffentlicht(neben, by: @hans) }
      assert_includes gepokt.map(&:first), gast
      assert_match(/im Nebenfaden von Aufgabe/, gepokt.find { |a, _| a == gast }.last)
    end
  end

  test "Heartbeat quittiert nur das gelesene Flag" do
    t1 = 2.minutes.ago.floor(6); t2 = 1.minute.ago.floor(6)
    @agent.update_column(:inbox_run_requested_at, t2)   # neuer Weckruf, nach dem Lesen von t1
    @agent.weckruf_quittieren!(t1)
    assert_equal t2, @agent.reload.inbox_run_requested_at, "das neue Flag bleibt stehen"
    @agent.weckruf_quittieren!(t2)
    assert_nil @agent.reload.inbox_run_requested_at
  end
end
