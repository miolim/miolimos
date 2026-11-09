require "test_helper"

# #2278 Stufe 2: Gespräch umsortieren — verschieben, zurückholen, befördern.
class GespraechUmbau2278Test < ActiveSupport::TestCase
  setup do
    @hans = create_human
    grant(@hans, "KnowledgeItem", %w[read create update])
    grant(@hans, "Task", %w[read create update])
    @task = Task.create!(title: "Gespräch", creator: @hans, assignee: @hans, status: :open,
                         description: "Text mit ==gelb|Stelle==^ab12cd34 darin.\n")
    @umbau = GespraechUmbau.new(@task, actor: @hans)
  end

  def antwort!(text, eltern: @task, anker: nil, zeit: Time.current)
    r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text,
                         topics: [], contacts: [], tags: [])
    spalten = eltern.is_a?(Task) ? { parent_type: "Task", parent_id_int: eltern.id } :
                                   { parent_type: "KnowledgeItem", parent_uuid: eltern.uuid }
    r.update_columns(title: nil, bezug_anker: anker, published_at: zeit, **spalten)
    r
  end

  def haupt = KnowledgeItem.replies_for(@task, viewer: @hans).map { |r| r.body.strip }

  test "verschieben in den Nebenfaden und zurueck" do
    with_isolated_miolimos_base do
      a = antwort!("A", zeit: 3.minutes.ago)
      b = antwort!("B", zeit: 2.minutes.ago)
      c = antwort!("C", zeit: 1.minute.ago)
      @umbau.verschieben!(b, ziel: a)
      assert_equal %w[A C], haupt
      assert_equal ["B"], KnowledgeItem.replies_for(a.reload, viewer: @hans).map { |r| r.body.strip }
      assert_equal @task, b.reload.faden_aufgabe

      @umbau.verschieben!(b.reload, ziel: GespraechUmbau::HAUPTSTROM)
      assert_equal %w[A B C], haupt
      assert c
    end
  end

  test "mit allen folgenden" do
    with_isolated_miolimos_base do
      a = antwort!("A", zeit: 3.minutes.ago)
      b = antwort!("B", zeit: 2.minutes.ago)
      antwort!("C", zeit: 1.minute.ago)
      @umbau.verschieben!(b, ziel: a, folgende: true)
      assert_equal %w[A], haupt
      assert_equal %w[B C], KnowledgeItem.replies_for(a.reload, viewer: @hans).map { |r| r.body.strip }
    end
  end

  test "kein Kreis, kein fremdes Gespraech" do
    with_isolated_miolimos_base do
      a = antwort!("A")
      b = antwort!("B", eltern: a)
      assert_raises(GespraechUmbau::Fehler) { @umbau.verschieben!(a, ziel: a) }
      assert_raises(GespraechUmbau::Fehler) { @umbau.verschieben!(a, ziel: b) }
      andere = Task.create!(title: "Andere", creator: @hans, status: :open)
      fremd = antwort!("F", eltern: andere)
      assert_raises(GespraechUmbau::Fehler) { @umbau.verschieben!(fremd, ziel: a) }
    end
  end

  test "Faden an einer Stelle zurueckholen" do
    with_isolated_miolimos_base do
      antwort!("Haupt", zeit: 2.minutes.ago)
      antwort!("Zur Stelle", anker: "ab12cd34", zeit: 1.minute.ago)
      @umbau.zurueckholen!(@task, "ab12cd34")
      assert_equal ["Haupt", "Zur Stelle"], haupt
      assert_equal({}, KnowledgeItem.stellen_zahlen(@task, viewer: @hans))
    end
  end

  test "Nebenfaden zur eigenen Aufgabe machen: Antworten ziehen mit, Verweis bleibt" do
    with_isolated_miolimos_base do
      a = antwort!("Hauptfrage")
      antwort!("**Wie zaehlt** das BBSR?", eltern: a, zeit: 2.minutes.ago)
      antwort!("Antwort darauf", eltern: a, zeit: 1.minute.ago)
      neu = @umbau.befoerdern!(a)
      assert_equal "Wie zaehlt das BBSR?", neu.title
      assert_equal @task.id, neu.parent_id, "Unteraufgabe der alten"
      assert neu.published_at
      assert_includes neu.description, "[[##{@task.id}]]"
      assert_equal ["**Wie zaehlt** das BBSR?", "Antwort darauf"], KnowledgeItem.replies_for(neu).map { |r| r.body.strip }
      verweis = KnowledgeItem.replies_for(a.reload, viewer: @hans)
      assert_equal 1, verweis.size
      assert_includes verweis.first.body, "[[##{neu.id}]]"
    end
  end

  test "Faden an einer Stelle befoerdern: Zitat der Stelle in der Beschreibung" do
    with_isolated_miolimos_base do
      antwort!("Was heisst Stelle?", anker: "ab12cd34")
      neu = @umbau.befoerdern!(@task, "ab12cd34", titel: "Eigene Frage")
      assert_equal "Eigene Frage", neu.title
      assert_includes neu.description, "> Stelle"
      assert_equal 1, KnowledgeItem.stellen_zahlen(@task, viewer: @hans)["ab12cd34"], "nur noch der Verweis"
    end
  end

  # ── #2295 (Testaudit, Block b) ──────────────────────────────────────────

  test "2295: fremde Entwuerfe bleiben liegen und geben nicht den Titel" do
    with_isolated_miolimos_base do
      mia = create_human(name: "Mia", password: "secretsecret")
      CapabilityDefaults.grant_full!(mia)
      a = antwort!("Hauptfrage")
      entwurf = antwort!("Mias privater Entwurf", eltern: a, zeit: 3.minutes.ago)
      entwurf.update_columns(creator_id: mia.id, published_at: nil)
      antwort!("Wie zaehlt das BBSR?", eltern: a, zeit: 2.minutes.ago)
      neu = @umbau.befoerdern!(a)
      assert_equal "Wie zaehlt das BBSR?", neu.title, "Titel aus der ersten VEROEFFENTLICHTEN Antwort"
      assert_equal a.uuid, entwurf.reload.parent_uuid, "fremder Entwurf bleibt, wo er war"
      assert_not_includes KnowledgeItem.replies_for(neu, viewer: mia).map(&:uuid), entwurf.uuid

      # zurueckholen laesst den Entwurf ebenfalls liegen
      b = antwort!("B"); c = antwort!("C", eltern: b)
      e2 = antwort!("Entwurf 2", eltern: b); e2.update_columns(creator_id: mia.id, published_at: nil)
      @umbau.zurueckholen!(b)
      assert_equal "Task", c.reload.parent_type
      assert_equal b.uuid, e2.reload.parent_uuid
    end
  end

  test "2295: mit allen folgenden nimmt keine Entwuerfe mit" do
    with_isolated_miolimos_base do
      a = antwort!("A", zeit: 3.minutes.ago); b = antwort!("B", zeit: 2.minutes.ago)
      d = antwort!("eigener Entwurf", zeit: 1.minute.ago); d.update_columns(published_at: nil)
      @umbau.verschieben!(b, ziel: a, folgende: true)
      assert_equal "Task", d.reload.parent_type, "Entwurf bleibt im Hauptstrom"
    end
  end

  test "2295: umhaengen ist eine Transaktion — scheitert eine, bleibt alles" do
    with_isolated_miolimos_base do
      a = antwort!("A", zeit: 4.minutes.ago); b = antwort!("B", zeit: 3.minutes.ago); c = antwort!("C", zeit: 2.minutes.ago)
      # c laesst sich nicht speichern (leerer Dateipfad verletzt die Validierung)
      c.update_columns(file_path: "")
      assert_raises(ActiveRecord::RecordInvalid) { @umbau.verschieben!(b, ziel: a, folgende: true) }
      assert_equal "Task", b.reload.parent_type, "B wurde NICHT alleine verschoben"
      assert_equal %w[A B C], haupt
    end
  end

  test "2295: Verweis traegt die Themen der Aufgabe und entsteht in der Transaktion" do
    with_isolated_miolimos_base do
      thema = create_topic(creator: @hans, name: "Thema")
      TaskTopic.create!(task: @task, topic: thema, position: 1)
      a = antwort!("Hauptfrage"); antwort!("Nebenfrage", eltern: a)
      neu = @umbau.befoerdern!(a)
      verweis = KnowledgeItem.replies_for(a.reload, viewer: @hans).first
      assert_includes verweis.body, "[[##{neu.id}]]"
      assert_equal [thema.id], verweis.topics.pluck(:id)
    end
  end
end
