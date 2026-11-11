require "test_helper"

# #2321 (Hans): Nebenfäden-Card. Hält fest, welche Fäden eine Card hat und in
# welcher Reihenfolge — und dass der Knopf dasselbe zählt wie die Card.
class NebenfadenUebersicht2321Test < ActiveSupport::TestCase
  setup do
    @hans = create_human
    @mia  = create_human
    [@hans, @mia].each { |u| grant(u, "KnowledgeItem", %w[read create update]) }
    # Zweite Stelle steht im Text VOR der ersten angelegten — die Reihenfolge
    # muss dem Text folgen, nicht dem Anlegen.
    @task = Task.create!(title: "Feed", creator: @hans, status: :open,
                         description: "Erst ==gelb|vorn==^bbbb0002, dann ==hinten==^aaaa0001.\n")
  end

  def antwort!(text, eltern: @task, anker: nil, zeit: Time.current, von: @hans, veroeffentlicht: true)
    r = FileProxy.create(actor: von, title: "R", item_type: :reply, content: text, topics: [], contacts: [], tags: [])
    sp = eltern.is_a?(Task) ? { parent_type: "Task", parent_id_int: eltern.id } : { parent_type: "KnowledgeItem", parent_uuid: eltern.uuid }
    r.update_columns(title: nil, bezug_anker: anker, published_at: (veroeffentlicht ? zeit : nil), created_at: zeit, **sp)
    r
  end

  def kurz(f) = [f.eltern.is_a?(Task) ? "task" : f.eltern.body.strip, f.anker]

  test "nach Auftreten: Wurzel-Stellen nach Textposition, dann je Antwort Stellen und ganzer Faden" do
    with_isolated_miolimos_base do
      antwort!("an hinten", anker: "aaaa0001", zeit: 5.minutes.ago)
      antwort!("an vorn", anker: "bbbb0002", zeit: 4.minutes.ago)
      a = antwort!("Antwort A mit ==x==^cccc0003", zeit: 3.minutes.ago)
      antwort!("zu A ganz", eltern: a, zeit: 2.minutes.ago)
      antwort!("zu A Stelle", eltern: a, anker: "cccc0003", zeit: 1.minute.ago)
      antwort!("Antwort B ohne Faden", zeit: 30.seconds.ago)

      u = NebenfadenUebersicht.new(@task.reload, viewer: @hans)
      assert_equal [["task", "bbbb0002"], ["task", "aaaa0001"],
                    ["Antwort A mit ==x==^cccc0003", "cccc0003"], ["Antwort A mit ==x==^cccc0003", nil]],
                   u.faeden.map { |f| kurz(f) }
      assert_equal 2, u.gruppen.size, "Antwort B ohne Faden bildet keine Gruppe"
      assert_equal 1, u.gruppen.last.nummer
      assert_equal 2, u.gruppen.last.gesamt

      # Zeitlich: neueste Aktivität zuerst.
      assert_equal [["Antwort A mit ==x==^cccc0003", "cccc0003"], ["Antwort A mit ==x==^cccc0003", nil],
                    ["task", "bbbb0002"], ["task", "aaaa0001"]],
                   u.zeitlich.map { |f| kurz(f) }
    end
  end

  test "der Knopf zählt dasselbe wie die Card — inklusive fremder Entwürfe, die nicht zählen" do
    with_isolated_miolimos_base do
      antwort!("an vorn", anker: "bbbb0002")
      antwort!("noch einer an vorn", anker: "bbbb0002")
      a = antwort!("Antwort A")
      antwort!("zu A ganz", eltern: a)
      antwort!("Mias Entwurf an hinten", anker: "aaaa0001", von: @mia, veroeffentlicht: false)

      assert_equal 2, NebenfadenUebersicht.new(@task, viewer: @hans).anzahl
      assert_equal 2, NebenfadenUebersicht.anzahl(@task, viewer: @hans)
      # Mia sieht ihren eigenen Entwurf als Faden.
      assert_equal 3, NebenfadenUebersicht.new(@task, viewer: @mia).anzahl
      assert_equal 3, NebenfadenUebersicht.anzahl(@task, viewer: @mia)
    end
  end

  test "verwaiste Stelle (Markierung gelöscht) steht am Ende ihrer Gruppe, nicht weg" do
    with_isolated_miolimos_base do
      antwort!("weg", anker: "dead0000")
      antwort!("an hinten", anker: "aaaa0001")
      u = NebenfadenUebersicht.new(@task, viewer: @hans)
      assert_equal %w[aaaa0001 dead0000], u.faeden.map(&:anker)
    end
  end

  test "ohne Fäden: leer" do
    with_isolated_miolimos_base do
      antwort!("nur Hauptstrom")
      assert NebenfadenUebersicht.new(@task, viewer: @hans).leer?
      assert_equal 0, NebenfadenUebersicht.anzahl(@task, viewer: @hans)
    end
  end
end
