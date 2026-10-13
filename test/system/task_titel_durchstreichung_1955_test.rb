require "application_system_test_case"

# #1955 (Hans): „Wenn man eine Aufgabe reaktiviert, also das Häkchen entfernt,
# bleibt der Aufgabentitel weiter durchgestrichen, bis man die Aufgabe einmal
# refreshed."
#
# Ursache: Das Titelfeld trägt `data-turbo-permanent` (#1175 — sonst
# überschreibt ein Broadcast gerade getippten Text). Turbo nimmt es damit von
# JEDEM Austausch aus, mitsamt seiner Klassen; die Durchstreichung hing als
# Klasse am Feld und konnte nie nachziehen. Jetzt steht der Zustand am Rahmen
# (`data-task-done`), der beim Umschalten ohnehin ersetzt wird.
class TaskTitelDurchstreichung1955Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Topic Actor KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    @task = Task.create!(title: "Erledigte Aufgabe", creator: @hans,
                         status: :done, completed_at: 1.hour.ago)
  end

  def strich
    page.evaluate_script(
      "(() => { const f = document.getElementById('task_title_#{@task.id}');" \
      "  return f ? getComputedStyle(f).textDecorationLine : null; })()"
    )
  end

  def haekchen
    find("article[data-uuid='task:#{@task.id}'] [data-task-done-toggle]", match: :first)
  end

  test "#1955: das Haekchen entfernen nimmt die Durchstreichung sofort mit" do
    visit "/dashboard?stack=task:#{@task.id}"
    assert_selector "#task_title_#{@task.id}", wait: 15
    assert_equal "line-through", strich, "eine erledigte Aufgabe ist durchgestrichen"

    haekchen.click
    # Der Austausch des Rahmens läuft über einen Turbo-Stream — warten, bis der
    # Zustand am Rahmen steht, und DANN das permanente Feld messen.
    assert_selector "article[data-uuid='task:#{@task.id}'] [data-task-done='false']", wait: 10
    assert_equal "none", strich,
                 "nach dem Reaktivieren darf nichts mehr durchgestrichen sein — ohne Neuladen"
    assert_not @task.reload.done?
  end

  # Und die Gegenrichtung: abhaken streicht sofort durch.
  test "#1955: abhaken streicht den Titel sofort durch" do
    @task.update!(status: :open, completed_at: nil)
    visit "/dashboard?stack=task:#{@task.id}"
    assert_selector "#task_title_#{@task.id}", wait: 15
    assert_equal "none", strich

    haekchen.click
    assert_selector "article[data-uuid='task:#{@task.id}'] [data-task-done='true']", wait: 10
    assert_equal "line-through", strich
  end
end
