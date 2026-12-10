require "application_system_test_case"

# #2848 (aus immoOS #1742 übernommen; Hans dort: „bei der Neuanlage keine Card
# mehr öffnen, sondern das neu angelegte Item nur in der Card, aus der es
# angelegt wurde, anzeigen"): Wartepunkt aus der Aufgabe — vorher führte das
# Anlegen auf die Wartepunkt-Seite, der Stapel war weg.
class AnlegenInCard1742Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Awaiting KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update]) }
    @task = Task.create!(title: "Quelle 1742", creator: @hans, assignee: @hans)
    @nachbar = Task.create!(title: "Nachbar 1742", creator: @hans, assignee: @hans)
    # Mit einem Wartepunkt ist der Abschnitt sichtbar (leere sind ausgeblendet).
    Awaiting.create!(title: "Schon einer", follow_up_at: Date.tomorrow, creator: @hans, task: @task)
    login_as(@hans)
  end

  test "Wartepunkt aus der Aufgabe: der Stapel bleibt, die Card zeigt den neuen" do
    visit "/tasks?stack=task:#{@task.id},task:#{@nachbar.id}"
    card = "[data-uuid='task:#{@task.id}']"
    assert_selector "[data-uuid='task:#{@nachbar.id}']", wait: 10
    page.execute_script("window.__ohneNeuladen1742 = true")

    find("#{card} [data-ui-icon='aufgabe_felder_umschalten']").click
    find("#{card} [data-ui-icon='wartepunkt_aus_aufgabe_klappen']", wait: 5).click
    find("#task_awaiting_#{@task.id} textarea").send_keys("Antwort von Erika")
    find("#task_awaiting_#{@task.id} [data-ui-icon='wartepunkt_aus_aufgabe_anlegen']").click

    assert_selector card, text: "Antwort von Erika", wait: 10
    assert_selector "[data-uuid='task:#{@nachbar.id}']"
    assert page.evaluate_script("window.__ohneNeuladen1742 === true"), "die Seite darf nicht neu laden"
    assert_equal 2, @task.awaitings.count
  end
end
