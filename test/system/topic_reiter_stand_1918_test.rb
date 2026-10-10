require "application_system_test_case"

# #1918 (Hans): „Wenn die Topic-Card wie /topics/bls-alumni den Stack eröffnet
# und ich dort Wissens-Cards geöffnet habe, dann sind diese, nachdem ich den
# Stack gewechselt und dann wieder zurückgekommen bin, wieder geschlossen."
#
# Der Grund war der REITER, nicht die Art der Cards: Eine Themen-Card trägt
# ihren Reiter in der Kennung (`list:topic:<slug>:knowledge`), nur der
# Aufgaben-Reiter kommt ohne Suffix. Beim Wiederaufruf von `/topics/<slug>`
# rendert der Server den Aufgaben-Reiter, und der exakte Vergleich verwarf den
# gemerkten Stand.
#
# Hier läuft der ganze Weg im Browser: Stapel aufbauen, weg, zurück.
class TopicReiterStand1918Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "KnowledgeItem", %w[read create update])
    grant(@hans, "Topic", %w[read])
    grant(@hans, "Task", %w[read])

    @tmp_base = Pathname.new(Dir.mktmpdir("miolim-1918-"))
    @original_base = FileProxy::BASE_PATH
    FileProxy.send(:remove_const, :BASE_PATH)
    FileProxy.const_set(:BASE_PATH, @tmp_base)
    FileUtils.mkdir_p(@tmp_base.join("knowledge/notes"))

    @thema = create_topic(creator: @hans, name: "BLS Alumni")
    @items = %w[alpha beta].map do |name|
      rel = "knowledge/notes/#{name}.md"
      File.write(@tmp_base.join(rel), "# #{name.capitalize}\n\nInhalt.\n")
      ki = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: name.capitalize,
                                 item_type: "note", creator: @hans, file_path: rel,
                                 body: "Inhalt von #{name}.", content_hash: "h-#{name}")
      KnowledgeItemTopic.create!(knowledge_item_uuid: ki.uuid, topic: @thema)
      ki
    end
    login_as(@hans)
  end

  teardown do
    if @original_base
      FileProxy.send(:remove_const, :BASE_PATH)
      FileProxy.const_set(:BASE_PATH, @original_base)
    end
    FileUtils.remove_entry(@tmp_base) if @tmp_base&.exist?
  end

  def kennungen
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll('#blade_stack_container .stack-card[data-uuid]'))
           .map(k => k.dataset.uuid)
    JS
  end

  test "ein Stapel im Wissens-Reiter kommt nach einem Wechsel zurueck" do
    # So, wie Hans ihn verlässt: Wissens-Reiter plus zwei Wissens-Cards.
    liste = "list:topic:#{@thema.slug}:knowledge"
    visit "/topics/#{@thema.slug}?stack=#{[ liste, *@items.map(&:uuid) ].join(',')}"
    assert_selector "#blade_stack_container .stack-card[data-uuid]", count: 3
    sleep 1.0
    assert_equal [ liste, *@items.map(&:uuid) ], kennungen

    # Stack wechseln …
    visit "/dashboard"
    sleep 0.8
    # … und ohne Parameter zurückkommen, genau wie im Bericht.
    visit "/topics/#{@thema.slug}"
    sleep 2.0

    jetzt = kennungen
    assert_equal 3, jetzt.size,
                 "die beiden Wissens-Cards müssen zurückkommen, gefunden: #{jetzt.inspect}"
    assert_equal liste, jetzt.first,
                 "und zwar im Wissens-Reiter, nicht als zweite Listen-Card"
    assert_equal @items.map(&:uuid).sort, jetzt.drop(1).sort
  end

  # Die Gegenprobe: Der Aufgaben-Reiter funktionierte schon vorher und muss es
  # weiter tun — sonst hätte der Fix das Gegenteil bewirkt.
  test "ein Stapel im Aufgaben-Reiter kommt weiter zurueck" do
    aufgabe = Task.create!(title: "Etwas tun", creator: @hans, status: "open")
    TaskTopic.create!(task: aufgabe, topic: @thema, position: 1)
    liste = "list:topic:#{@thema.slug}"

    visit "/topics/#{@thema.slug}?stack=#{liste},task:#{aufgabe.id}"
    assert_selector "#blade_stack_container .stack-card[data-uuid]", count: 2
    sleep 1.0

    visit "/dashboard"
    sleep 0.8
    visit "/topics/#{@thema.slug}"
    sleep 2.0

    assert_equal [ liste, "task:#{aufgabe.id}" ], kennungen
  end
end
