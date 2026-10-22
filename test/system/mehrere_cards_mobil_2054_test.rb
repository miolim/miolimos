require "application_system_test_case"

# #2054 (Hans): „Im Moment lassen sich mehrere Cards nicht mobil im Stack
# öffnen, weil der Stack immer ersetzt wird." Seine Entscheidung: auf dem
# Handy anhängen statt ersetzen — „zurück" geht über das Schließen der Karte.
#
# Die reine Entscheidung prüft test/javascript/blade_open_menu.test.js. Hier
# läuft der Weg im Browser, und zwar in der Breite, auf die es ankommt: Die
# Grenze steht bei 767px (lib/blade_stack_present, MOBIL_BIS).
class MehrereCardsMobil2054Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Topic Task Actor KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)
    @thema = create_topic(creator: @hans, name: "Handythema")
    @eins  = aufgabe("Erste Aufgabe", 1)
    @zwei  = aufgabe("Zweite Aufgabe", 2)
  end

  def aufgabe(titel, position)
    task = Task.create!(title: titel, creator: @hans, assignee: @hans, status: "open")
    TaskTopic.create!(task: task, topic: @thema, position: position)
    task
  end

  def karten
    page.evaluate_script(
      "[...document.querySelectorAll('#blade_stack_container .stack-card')].map(c => c.dataset.uuid)"
    )
  end

  # Genau den Aufgaben-Link treffen: In der Zeile steht links noch der
  # Themen-Punkt, der ebenfalls ein <a> ist — `match: :first` erwischte den
  # und navigierte zum Thema, statt eine Karte zu öffnen.
  def zeile_tippen(task)
    find("li#task_row_#{task.id} a[data-blade-link-id-value='#{task.id}']", match: :first).click
    assert_selector ".stack-card[data-uuid='task:#{task.id}']", wait: 15
  end

  test "auf Handybreite bleibt die erste Karte stehen" do
    page.driver.resize(390, 780)
    visit "/topics/#{@thema.slug}"
    assert_selector "#blade_stack_container .stack-card", wait: 15

    zeile_tippen(@eins)
    zeile_tippen(@zwei)

    # Beide Karten stehen — vorher ersetzte der zweite Tipp die erste.
    assert_includes karten, "task:#{@eins.id}", "die zuerst geöffnete Karte bleibt"
    assert_includes karten, "task:#{@zwei.id}"
    # Und sie stehen rechts der Liste, in der Reihenfolge der Einfügung:
    # die neuere direkt neben der aufrufenden Liste (Öffnungsart „rechts").
    assert_equal "list:topic:#{@thema.slug}", karten.first
  end

  # Gegenprobe: Am großen Schirm gilt weiter „ersetzen" — sonst hätte ich
  # nicht die Handy-Regel gebaut, sondern die Regel überall geändert.
  test "am grossen Schirm ersetzt der Klick weiterhin" do
    page.driver.resize(1400, 900)
    visit "/topics/#{@thema.slug}"
    assert_selector "#blade_stack_container .stack-card", wait: 15

    zeile_tippen(@eins)
    zeile_tippen(@zwei)

    assert_includes     karten, "task:#{@zwei.id}"
    assert_not_includes karten, "task:#{@eins.id}",
                        "am Schreibtisch ersetzt der Klick, was rechts stand"
  end

  teardown do
    page.driver.resize(1400, 900)
  end
end
