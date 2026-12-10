require "application_system_test_case"

# #2845 (aus immoOS #1717/#2359 übernommen): Klappt ein Knopf ein Formular in
# der Card auf, steht der Cursor im ersten Feld — die Regel liegt an EINER
# Stelle (lib/formular_fokus, Entscheidung per node-Test
# test/javascript/formular_fokus.test.js). Hier: der Weg vom Knopf dorthin.
class FormularFokus2359Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Awaiting].each { |rt| grant(@hans, rt, %w[read create update]) }
    @task = Task.create!(title: "Fokus 2359", creator: @hans, assignee: @hans)
    # Ohne Wartepunkt ist der Abschnitt leer und ausgeblendet.
    Awaiting.create!(title: "Schon einer", follow_up_at: Date.tomorrow, creator: @hans, task: @task)
    login_as(@hans)
  end

  test "Wartepunkt aus der Aufgabe: Cursor im ersten Feld" do
    visit "/tasks?stack=task:#{@task.id}"
    assert_selector "[data-uuid='task:#{@task.id}']", wait: 10
    assert page.evaluate_script("typeof window.formularFokus === 'function'"), "lib/formular_fokus geladen"
    # Die Details der Aufgabe sind zugeklappt — erst öffnen.
    find("[data-uuid='task:#{@task.id}'] [data-ui-icon='aufgabe_felder_umschalten']").click
    find("[data-uuid='task:#{@task.id}'] [data-ui-icon='wartepunkt_aus_aufgabe_klappen']", wait: 5).click
    assert_selector "#task_awaiting_#{@task.id}:not([hidden]) textarea:focus", wait: 5
  end
end
