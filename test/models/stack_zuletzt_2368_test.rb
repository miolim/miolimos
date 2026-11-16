require "test_helper"

# #2368 (Hans): „Zuletzt geöffnet" für Stacks — erste Card mit Symbol, und je
# erster Card nur der jüngste Stack (Variante a).
class StackZuletzt2368Test < ActiveSupport::TestCase
  setup do
    # member, nicht admin: sonst sieht er alles und der Sichtbarkeitstest wäre leer.
    @hans = create_human(email: "sz-#{SecureRandom.hex(3)}@t.local", role: :member)
    grant(@hans, "Task", %w[read])
    @a = Task.create!(title: "Erste Aufgabe", creator: @hans, status: :open)
    @b = Task.create!(title: "Zweite Aufgabe", creator: @hans, status: :open)
    @c = Task.create!(title: "Dritte Aufgabe", creator: @hans, status: :open)
  end

  def snap(karten, vor:, key: "tasks.stack.history", pfad: nil)
    StackSnapshot.create!(actor: @hans, history_key: key, dedup_key: karten.join(","),
                          trail: [ karten ], current: 0, saved_at: vor.ago, pfad: pfad)
  end

  def zeilen(anzahl = 5) = StackZuletzt.fuer(@hans, anzahl)

  test "je erster Card nur der juengste Stack, neueste zuerst" do
    snap([ "task:#{@a.id}", "task:#{@b.id}" ], vor: 3.hours)
    snap([ "task:#{@c.id}" ],                  vor: 2.hours)
    snap([ "task:#{@a.id}", "task:#{@c.id}", "task:#{@b.id}" ], vor: 1.hour)

    z = zeilen
    assert_equal [ "Erste Aufgabe", "Dritte Aufgabe" ], z.map(&:titel)
    assert_equal 2, z.first.weitere, "die juengere Variante mit drei Cards gewinnt"
    assert_equal [ "Erste Aufgabe", "Dritte Aufgabe", "Zweite Aufgabe" ], z.first.alle_titel
    assert_equal "tasks", z.first.icon
  end

  test "Adresse: gemerkte Seite, sonst aus dem Fach abgeleitet" do
    snap([ "task:#{@a.id}", "task:#{@b.id}" ], vor: 2.hours, key: "knowledge.stack.history")
    snap([ "task:#{@c.id}" ], vor: 1.hour, pfad: "/topics/irgendwas")
    pfade = zeilen.map(&:pfad)
    assert_equal "/topics/irgendwas?stack=task%3A#{@c.id}", pfade.first
    assert_equal "/knowledge_items?stack=#{CGI.escape("task:#{@a.id},task:#{@b.id}")}", pfade.last
  end

  test "Reiter einer Themen-Card sind dieselbe erste Card" do
    thema = Topic.create!(name: "Probe", slug: "probe-#{SecureRandom.hex(2)}", creator: @hans)
    grant(@hans, "Topic", %w[read])
    snap([ "list:topic:#{thema.slug}:knowledge", "task:#{@a.id}" ], vor: 2.hours, key: "stack.history.list:topic:#{thema.slug}")
    snap([ "list:topic:#{thema.slug}", "task:#{@b.id}" ], vor: 1.hour, key: "stack.history.list:topic:#{thema.slug}")
    z = zeilen
    assert_equal 1, z.size
    assert_equal [ thema.name, "Zweite Aufgabe" ], z.first.alle_titel
  end

  test "ein Stack aus nur einer Liste faellt weg (die Liste hat ihren eigenen Eintrag)" do
    snap([ "list:tasks" ], vor: 1.hour, key: "stack.history.list:tasks")
    snap([ "list:tasks", "task:#{@a.id}" ], vor: 2.hours, key: "stack.history.list:tasks")
    z = zeilen
    assert_equal 1, z.size
    assert_equal 1, z.first.weitere
  end

  test "geloeschte oder unsichtbare erste Card: Zeile faellt weg" do
    fremd = create_human(email: "fr-#{SecureRandom.hex(3)}@t.local")
    geheim = Task.create!(title: "Geheim", creator: fremd, status: :open)
    snap([ "task:#{geheim.id}", "task:#{@a.id}" ], vor: 1.hour)
    snap([ "task:999999999" ], vor: 2.hours)
    snap([ "task:#{@b.id}" ], vor: 3.hours)
    assert_equal [ "Zweite Aufgabe" ], zeilen.map(&:titel)
  end

  test "Anzahl begrenzt, 0 und ohne Actor leer, fremde Snapshots unsichtbar" do
    snap([ "task:#{@a.id}" ], vor: 1.hour)
    snap([ "task:#{@b.id}" ], vor: 2.hours)
    assert_equal 1, zeilen(1).size
    assert_equal [], zeilen(0)
    assert_equal [], StackZuletzt.fuer(nil, 5)
    andere = create_human(email: "an-#{SecureRandom.hex(3)}@t.local")
    assert_equal [], StackZuletzt.fuer(andere, 5)
  end

  test "listen_kern spiegelt die JS-Regel" do
    assert_equal "list:topic:x", StackSnapshot.listen_kern("list:topic:x:agent")
    assert_equal "list:topic:x", StackSnapshot.listen_kern("list:topic:x")
    assert_equal "list:tasks",   StackSnapshot.listen_kern("list:tasks")
    assert_equal "task:5",       StackSnapshot.listen_kern("task:5")
  end
end
