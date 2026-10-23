require "test_helper"

# #2064 (Hans): „Mobil werden die Aufgaben auf dem Aufgabenreiter in der Topic
# Card nicht vollständig angezeigt. Der Zähler scheint aber zu stimmen."
#
# Der Zähler stimmte. Die Liste zeigte nur Aufgaben ohne Eltern als Zeile und
# verließ sich darauf, dass Unteraufgaben eingeklappt unter ihrer
# Eltern-Aufgabe erscheinen — was nur trägt, solange die Eltern-Aufgabe in
# derselben Liste eine Zeile hat. Gemessen auf der Produktion: 34 offene
# Aufgaben waren unerreichbar, 31 davon Kinder einer ERLEDIGTEN Aufgabe.
class VerwaisteUnteraufgaben2064Test < ActiveSupport::TestCase
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2064-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @topic = Topic.create!(name: "Thema", slug: "t-#{SecureRandom.hex(3)}", creator: @hans)
    @eltern = aufgabe("Sammelaufgabe")
    @kind   = aufgabe("Offene Unterfrage", parent: @eltern)
  end

  def aufgabe(titel, parent: nil, status: :open, im_thema: true)
    t = Task.create!(title: titel, creator: @hans, assignee: @hans, status: status, parent: parent)
    TaskTopic.create!(task: t, topic: @topic) if im_thema
    t
  end

  def zeilen(status: "open")
    TopicTasksState.new(topic: @topic, actor: @hans,
                        params: ActionController::Parameters.new(assignee_id: "all",
                                                                 task_status: status))
  end

  test "solange die Eltern-Aufgabe offen ist, bleibt das Kind eingeklappt" do
    ids = zeilen.open_tasks.map(&:id)
    assert_includes ids, @eltern.id
    assert_not_includes ids, @kind.id, "das Kind haengt unter der Eltern-Zeile, keine eigene"
  end

  # Der gemeldete Fall.
  test "ist die Eltern-Aufgabe erledigt, bekommt das offene Kind eine Zeile" do
    @eltern.update!(status: :done, completed_at: Time.current)
    ids = zeilen.open_tasks.map(&:id)
    assert_includes ids, @kind.id,
                    "sonst ist die Aufgabe offen, aber in der Liste nicht zu finden"
    assert_not_includes ids, @eltern.id
  end

  test "niemand erscheint doppelt" do
    @eltern.update!(status: :done, completed_at: Time.current)
    ids = zeilen(status: "all").open_tasks.map(&:id) + zeilen(status: "all").done_tasks.map(&:id)
    assert_equal ids.uniq, ids, "Aufgabe zweimal in der Liste"
  end

  # Mit „alle" hat die erledigte Eltern-Aufgabe wieder eine Zeile — dann
  # gehoert das Kind eingeklappt unter sie und nicht noch einmal daneben.
  test "bei Status alle haengt das Kind wieder unter der Eltern-Aufgabe" do
    @eltern.update!(status: :done, completed_at: Time.current)
    st = zeilen(status: "all")
    assert_includes st.done_tasks.map(&:id), @eltern.id
    assert_not_includes st.open_tasks.map(&:id), @kind.id
  end

  test "der Reiter-Zaehler und die Liste stimmen jetzt ueberein" do
    @eltern.update!(status: :done, completed_at: Time.current)
    weitere = aufgabe("Noch eine")
    assert_equal @topic.tasks.open.count, zeilen.open_tasks.count,
                 "Zaehler zaehlt alle offenen Aufgaben des Themas"
    assert_includes zeilen.open_tasks.map(&:id), weitere.id
  end

  # Dieselbe Annahme stand auch in der globalen Aufgabenliste.
  test "die globale Liste zeigt verwaiste Unteraufgaben ebenfalls" do
    @eltern.update!(status: :done, completed_at: Time.current)
    ids = TaskQuery.new(ActionController::Parameters.new(assignee_id: "all",
                                                         task_status: "open"),
                        actor: @hans).relation.map(&:id)
    assert_includes ids, @kind.id
    assert_not_includes ids, @eltern.id
  end
end
