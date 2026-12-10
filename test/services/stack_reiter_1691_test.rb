require "test_helper"

# #2847 (aus immoOS #1691 übernommen; Hans dort): „Bestünde eine Möglichkeit,
# die Tabs mit in die URL aufzunehmen?" — Der Server muss eine Adress-Kennung
# mit Reiter-Endung (`<uuid>.communication`) als DIE Card `<uuid>` verstehen;
# den Reiter stellt der Browser ein.
class StackReiter1691Test < ActiveSupport::TestCase
  setup do
    @hans = create_human(email: "sr-#{SecureRandom.hex(3)}@t.local")
    Current.actor = @hans
    @person = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Erika Muster",
                                    item_type: :person, file_path: "x/erika-#{SecureRandom.hex(3)}.md",
                                    content_hash: "h", body: "")
  end

  teardown { Current.actor = nil }

  test "die Endung wird abgestreift, die Card bleibt dieselbe, der Reiter steht in meta" do
    mit, ohne = BladeStackLoader.parse("#{@person.uuid}.communication,#{@person.uuid}")

    assert_equal @person, mit.record
    assert_equal @person.uuid, mit.stack_uuid, "die DOM-Kennung trägt nie einen Reiter"
    assert_equal({ tab: "communication" }, mit.meta)
    assert_nil ohne.meta
  end

  test "auch Listen tragen ihren Reiter hinter dem Punkt" do
    liste = BladeStackLoader.parse("list:time_entries.task").sole
    assert_equal "list:time_entries", liste.stack_uuid
    assert_equal({ tab: "task" }, liste.meta)
  end

  test "Hilfe-Schlüssel, Themen-Listen und Quellen tragen ihren Punkt bzw. Reiter selbst" do
    hilfe = BladeStackLoader.parse("help:ki.communication").sole
    assert_equal "help:ki.communication", hilfe.stack_uuid
    assert_equal "ki.communication", hilfe.record.key

    topic = create_topic(creator: @hans, slug: "beispiel-#{SecureRandom.hex(2)}")
    liste = BladeStackLoader.parse("list:topic:#{topic.slug}:knowledge").sole
    assert_equal "list:topic:#{topic.slug}:knowledge", liste.stack_uuid

    quelle = Source.create!(slug: "muster.2020", title: "Studie", csl_type: "article-journal", creator: @hans)
    assert_equal quelle, BladeStackLoader.parse("src:muster.2020").sole.record,
                 "ein Punkt im Quellen-Slug ist kein Reiter"
  end

  test "der Server-Snapshot trägt die Reiter — Dashboard und Verlauf verstehen sie" do
    StackSnapshot.record!(actor: @hans, history_key: DashboardController::LIST_HISTORY_KEY,
                          trail: [["list:dashboard", "#{@person.uuid}.communication"]], current: 0)

    tokens = StackSnapshot.latest_trail_tokens(actor: @hans, history_key: DashboardController::LIST_HISTORY_KEY)
    assert_equal ["list:dashboard", "#{@person.uuid}.communication"], tokens
    assert_equal ["list:dashboard", @person.uuid], BladeStackLoader.parse(tokens.join(",")).map(&:stack_uuid)

    eintrag = StackHistoryResolver.resolve(["#{@person.uuid}.communication"]).sole
    assert_equal "Erika Muster", eintrag[:title], "der Verlauf zeigt die Card, nicht „gelöscht“"
    assert_equal "person", eintrag[:item_type]
  end

  test "listen_kern: der Reiter hinter dem Punkt gehört nicht zur Card" do
    assert_equal @person.uuid, StackSnapshot.listen_kern("#{@person.uuid}.communication")
    assert_equal "list:time_entries", StackSnapshot.listen_kern("list:time_entries.topic")
    assert_equal "src:muster.2020", StackSnapshot.listen_kern("src:muster.2020")
  end
end
