require "application_system_test_case"

# #2844 (aus immoOS #1775 übernommen; Hans: „wird die ganze Überschrift
# violett statt nur der Link. Bitte auch alle anderen Fälle checken."):
# Ein Öffner ohne eigene Zeile (li/form/tr) färbt sich selbst, nicht sein
# Elternelement. Im Kern traf das den Antworten-Kopf der Aufgaben-Card: Ist
# die Antwort-Card offen, wurde die ganze Kopfzeile violett.
class OeffnerNurSelbst1775Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update]) }
    @task = Task.create!(title: "Öffner 1775", creator: @hans, assignee: @hans, description: "x")
    login_as(@hans)
  end

  test "der Knopf zur Antwort-Card wird violett, der Antworten-Kopf nicht" do
    visit "/tasks?stack=task:#{@task.id},antwort:task-#{@task.id}"
    knopf = "[data-uuid='task:#{@task.id}'] [data-antwort-in-card]"
    assert_selector "#{knopf}.stack-open", wait: 10

    kopf_offen, kopf_farbe, knopf_farbe = page.evaluate_script(<<~JS)
      (() => {
        const k = document.querySelector("#{knopf}")
        const kopf = k.parentElement
        return [kopf.classList.contains("stack-open"), getComputedStyle(kopf).color, getComputedStyle(k).color]
      })()
    JS
    assert_not kopf_offen, "der Antworten-Kopf trägt die Markierung nicht"
    assert_not_equal knopf_farbe, kopf_farbe, "nur der Knopf zeigt die offene Card an"
  end
end
