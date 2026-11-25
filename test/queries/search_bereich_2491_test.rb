require "test_helper"

# #2491 (Hans): Die Suche hat einen Bereich — alles, das aktuelle Projekt oder
# nur die offenen Cards. Geprüft wird die eine Definition (SearchQuery); der
# Suchschlitz und die Ergebnis-Card lesen beide dort.
class SearchBereich2491Test < ActiveSupport::TestCase
  setup do
    @hans   = create_human(email: "sb-#{SecureRandom.hex(3)}@t.local")
    grant(@hans, "KnowledgeItem", %w[read create update])
    @drin   = Topic.create!(name: "Projekt Drin",  slug: "drin-#{SecureRandom.hex(3)}",  creator: @hans, status: :active)
    @andere = Topic.create!(name: "Projekt Andere", slug: "andere-#{SecureRandom.hex(3)}", creator: @hans, status: :active)
  end

  def aufgabe(titel, topic = nil)
    t = Task.create!(creator: @hans, title: titel, status: :open)
    TaskTopic.create!(task: t, topic: topic) if topic
    t
  end

  def eintrag(titel, text, topic = nil, art: :note)
    ki = FileProxy.create(actor: @hans, title: titel, item_type: art, content: text, topics: [], contacts: [], tags: [])
    KnowledgeItemTopic.create!(knowledge_item_uuid: ki.uuid, topic: topic) if topic
    ki
  end

  def antwort(text, eltern)
    r  = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = eltern.is_a?(Task) ? { parent_type: "Task", parent_id_int: eltern.id } : { parent_type: "KnowledgeItem", parent_uuid: eltern.uuid }
    r.update_columns(title: nil, published_at: Time.current, **sp)
    r
  end

  def suche(text, bereich = nil) = SearchQuery.new(text, actor: @hans, bereich: bereich)

  # ── Payload ───────────────────────────────────────────────────────────

  test "Payload traegt den Bereich hinter einem Punkt und bleibt kommafrei" do
    payload = SearchQuery.encode_payload("Grundstück, Meier", "s:task:1,task:2")
    assert_includes payload, "."
    assert_not_includes payload, ","
    assert_equal ["Grundstück, Meier", "s:task:1,task:2"], SearchQuery.payload_zerlegen(payload)
    assert_equal "Grundstück, Meier", SearchQuery.decode_payload(payload)
  end

  test "alter Payload ohne Punkt heisst alles" do
    s = SearchQuery.aus_payload(SearchQuery.encode_payload("abc"), actor: @hans)
    assert_equal :alles, s.bereich_art
    assert_equal SearchQuery.encode_payload("abc"), s.payload
  end

  test "Payload ueberlebt den Rundweg mit Bereich" do
    s = suche("abc", "p:#{@drin.slug}")
    wieder = SearchQuery.aus_payload(s.payload, actor: @hans)
    assert_equal :projekt, wieder.bereich_art
    assert_equal @drin, wieder.topic
  end

  test "kaputter Bereichsteil wirft BadPayload" do
    assert_raises(SearchQuery::BadPayload) { SearchQuery.aus_payload("YWJj.!!!", actor: @hans) }
  end

  test "bereich_text: Unvollstaendiges heisst alles" do
    assert_nil SearchQuery.bereich_text(art: "projekt", projekt: "")
    assert_nil SearchQuery.bereich_text(art: "stack", karten: "")
    assert_nil SearchQuery.bereich_text(art: "quatsch", projekt: "x", karten: "y")
    assert_equal "p:x", SearchQuery.bereich_text(art: "projekt", projekt: "x", karten: "y")
    assert_equal "s:y", SearchQuery.bereich_text(art: "stack", projekt: "x", karten: "y")
  end

  # ── Projekt ───────────────────────────────────────────────────────────

  test "Projekt: Aufgaben nur aus dem Projekt" do
    a = aufgabe("Bereichsprobe eins", @drin)
    aufgabe("Bereichsprobe zwei", @andere)
    aufgabe("Bereichsprobe drei")
    assert_equal 3, suche("bereichsprobe").count(:tasks)
    assert_equal [a], suche("bereichsprobe", "p:#{@drin.slug}").records(:tasks, limit: 20)
  end

  test "Projekt: Eintraege und Kontakte nur aus dem Projekt" do
    with_isolated_miolimos_base do
      k = eintrag("Wissensprobe A", "Dachrinne", @drin)
      eintrag("Wissensprobe B", "Dachrinne", @andere)
      p = eintrag("Petra Wissensprobe", "Dachrinne", @drin, art: :person)
      im = suche("wissensprobe", "p:#{@drin.slug}")
      assert_equal [k.uuid], im.records(:knowledge_items, limit: 20).map(&:uuid)
      assert_equal [p.uuid], im.records(:contacts, limit: 20).map(&:uuid)
    end
  end

  test "Projekt: Antworten zaehlen ueber ihre Wurzel, auch im Nebenfaden" do
    with_isolated_miolimos_base do
      drin   = aufgabe("Wurzel drin", @drin)
      fremd  = aufgabe("Wurzel fremd", @andere)
      erste  = antwort("Fadenprobe oben", drin)
      zweite = antwort("Fadenprobe unten", erste)
      antwort("Fadenprobe fremd", fremd)
      ki     = eintrag("Eintrag drin", "x", @drin)
      dritte = antwort("Fadenprobe am Eintrag", ki)
      gefunden = suche("fadenprobe", "p:#{@drin.slug}").records(:replies, limit: 20).map(&:uuid)
      assert_equal [erste, zweite, dritte].map(&:uuid).sort, gefunden.sort
      assert_equal 4, suche("fadenprobe").count(:replies)
    end
  end

  test "Projekt: Kommunikation, Wiedervorlagen, Dokumente haengen am Projekt" do
    c1 = Communication.create!(direction: "inbound", subject: "Sammelprobe", body: "x", external_id: "sb-#{SecureRandom.hex(4)}")
    Communication.create!(direction: "inbound", subject: "Sammelprobe", body: "x", external_id: "sb-#{SecureRandom.hex(4)}")
    CommunicationTopic.create!(communication: c1, topic: @drin)
    w1 = Awaiting.create!(title: "Sammelprobe W", creator: @hans, follow_up_at: 1.week.from_now)
    Awaiting.create!(title: "Sammelprobe W2", creator: @hans, follow_up_at: 1.week.from_now)
    AwaitingTopic.create!(awaiting: w1, topic: @drin)
    im = suche("sammelprobe", "p:#{@drin.slug}")
    assert_equal [c1], im.records(:communications, limit: 20)
    assert_equal [w1], im.records(:awaitings, limit: 20)
  end

  test "Projekt: die Sammlung Themen entfaellt" do
    im = suche("projekt", "p:#{@drin.slug}")
    assert_not_includes im.sektionen, :topics
    assert_includes suche("projekt").sektionen, :topics
    assert_not_includes im.hit_sections, :topics
  end

  test "Projekt: unbekanntes oder unsichtbares Projekt findet NICHTS statt alles" do
    aufgabe("Bereichsprobe eins", @drin)
    s = suche("bereichsprobe", "p:gibt-es-nicht")
    assert_equal :projekt, s.bereich_art
    assert_nil s.topic
    assert_equal 0, s.total
  end

  # ── Stack ─────────────────────────────────────────────────────────────

  test "Stack: nur die offenen Aufgaben, Listen zaehlen nicht" do
    a = aufgabe("Stapelprobe eins")
    aufgabe("Stapelprobe zwei")
    s = suche("stapelprobe", "s:list:tasks,task:#{a.id}")
    assert_equal [a], s.records(:tasks, limit: 20)
    assert_equal 0, suche("stapelprobe", "s:list:tasks").total
  end

  test "Stack: Eintraege ueber ihre UUID, Antworten ueber die offene Wurzel" do
    with_isolated_miolimos_base do
      offen = eintrag("Stapelwissen offen", "Regenfass")
      eintrag("Stapelwissen zu", "Regenfass")
      a     = aufgabe("Traegt den Faden")
      r     = antwort("Regenfass in der Antwort", a)
      antwort("Regenfass woanders", aufgabe("Nicht offen"))
      s = suche("regenfass", "s:#{offen.uuid},task:#{a.id}")
      assert_equal [offen.uuid], s.records(:knowledge_items, limit: 20).map(&:uuid)
      assert_equal [r.uuid], s.records(:replies, limit: 20).map(&:uuid)
    end
  end

  test "Stack: fremde Kennungen und Unsinn schaden nicht" do
    a = aufgabe("Stapelprobe eins")
    s = suche("stapelprobe", "s:task:#{a.id},task:abc,settings:x,help:y,task:#{a.id}, ,';DROP")
    assert_equal [a], s.records(:tasks, limit: 20)
    assert_equal 1, s.total
  end

  test "Stack: Sichtbarkeit gilt weiter" do
    fremder = create_human(email: "sbf-#{SecureRandom.hex(3)}@t.local", role: :member)
    topic   = Topic.create!(name: "Zu", slug: "zu-#{SecureRandom.hex(3)}", creator: @hans, status: :active)
    a       = aufgabe("Stapelprobe geheim", topic)
    s = SearchQuery.new("stapelprobe", actor: fremder, bereich: "s:task:#{a.id}")
    assert_equal 0, s.count(:tasks)
  end

  test "Stack: mehr als MAX_KARTEN werden gekappt" do
    ids = (1..(SearchQuery::MAX_KARTEN + 20)).map { |i| "task:#{i}" }.join(",")
    assert_equal SearchQuery::MAX_KARTEN, suche("abc", "s:#{ids}").karten.size
  end
end
