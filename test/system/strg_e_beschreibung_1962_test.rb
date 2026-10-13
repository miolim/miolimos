require "application_system_test_case"

# #1962 (Hans): „Wenn das Beschreibungsfeld nicht den Fokus hat, kann ich es
# nicht per STRG+E ansprechen."
#
# Auf Produktion gemessen: Der Umschalter des Stapels baute auf JEDER Card die
# WISSENS-Adresse aus der Karten-Kennung —
# `/knowledge_items/task:1963/edit?in_stack=1` → 404 — und tat dann nichts. Auf
# einer Wissens-Card ging es (200), deshalb fiel es nie auf.
class StrgEBeschreibung1962Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic Actor Source].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    @task = Task.create!(title: "Tastenprobe", creator: @hans, status: "open",
                         description: "Eine Beschreibung zum Bearbeiten.")
  end

  # Capybara schickt Modifikatoren als Array; der Stapel hoert global auf
  # keydown, deshalb genuegt der Body als Ziel.
  def strg_e
    find("body").send_keys([ :control, "e" ])
  end

  def formular_offen?
    page.evaluate_script(
      "!!document.querySelector(\"article[data-uuid='task:#{@task.id}'] " \
      "[data-description-toggle-target='form']:not(.hidden)\")"
    )
  end

  test "#1962: Strg+E oeffnet die Beschreibung auch ohne Fokus darin" do
    visit "/dashboard?stack=task:#{@task.id}"
    assert_selector "article[data-uuid='task:#{@task.id}']", wait: 15
    sleep 0.8
    assert_not formular_offen?, "Vorbedingung: die Beschreibung steht in der Vorschau"

    # Card aktiv machen, ohne in die Beschreibung zu fassen — genau Hans' Lage.
    find("article[data-uuid='task:#{@task.id}'] .stack-spine").click
    sleep 0.4
    strg_e
    sleep 1.0

    assert formular_offen?, "Strg+E muss die Beschreibung zum Bearbeiten oeffnen"
  end

  test "#1962: Strg+E schaltet auch wieder zurueck" do
    visit "/dashboard?stack=task:#{@task.id}"
    assert_selector "article[data-uuid='task:#{@task.id}']", wait: 15
    sleep 0.8
    find("article[data-uuid='task:#{@task.id}'] [data-description-toggle-target='editBtn']").click
    sleep 0.6
    assert formular_offen?

    # NICHT woanders hinklicken: Ein Fokuswechsel speichert schon per Blur und
    # schliesst die Beschreibung — das Strg+E wuerde sie danach wieder oeffnen.
    # Und die Textarea selbst ist seit #709 unsichtbar (CM6 liegt darueber),
    # laesst sich also nicht als Ziel ansprechen. Deshalb hier das Ereignis
    # direkt ans Dokument, ohne den Fokus anzufassen — der Stapel hoert global.
    page.execute_script(
      "document.dispatchEvent(new KeyboardEvent('keydown', " \
      "{ key: 'e', ctrlKey: true, bubbles: true }))"
    )
    sleep 1.5

    assert_not formular_offen?, "ein zweites Strg+E speichert und geht zurueck zur Vorschau"
  end
end
