require "application_system_test_case"

# #2849 (aus immoOS #1924 übernommen): Jede Detail-Card nennt ihre Art in der
# ersten Zeile über der Werkzeugleiste (nicht im Spine-Text), Listen ihren
# Namen. R3 (Variante B): Spine-Symbol auf der Namenszeile, Kopier-Knopf auf
# der Werkzeugzeile, beide vertikal mittig.
class CardArt1924Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update]) }
    @task = Task.create!(title: "Probeaufgabe 2849", creator: @hans, assignee: @hans)
    @person = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Erika Beispiel", item_type: "person",
                                    creator: @hans, file_path: "x/erika-2849.md", content_hash: "h-2849")
    login_as(@hans)
  end

  # Abstand der vertikalen Mitten: Spine-Symbol ↔ Namenszeile und
  # Kopier-Knopf ↔ Werkzeugzeile.
  def versatz(uuid)
    evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector(#{"[data-uuid='#{uuid}']".to_json})
        const mitte = el => { const r = el.getBoundingClientRect(); return r.top + r.height / 2 }
        const kopf = card.querySelector(".stack-spine > .spine-kopf")
        const zeilen = card.querySelectorAll("[data-ui-label='Card-Werkzeugleiste'] > div")
        return [mitte(kopf.querySelector("svg")) - mitte(card.querySelector("[data-card-art]")),
                mitte(kopf.lastElementChild) - mitte(zeilen[zeilen.length - 1])]
      })()
    JS
  end

  test "Aufgabe und Person: Art oben, Spine daran ausgerichtet" do
    visit "/tasks?stack=task:#{@task.id},#{@person.uuid}"

    aufgabe = "[data-uuid='task:#{@task.id}']"
    # Bereit-Marke: der Spine-Kopf ist zum Hover-Schließen umgebaut (Desktop).
    assert_selector "#{aufgabe} .stack-spine[data-top-upgraded]", wait: 15
    within(aufgabe) do
      assert_selector "[data-card-art]", text: I18n.t("hilfe.arten.task")
      # Im Spine-Text steht die Art nicht (R2: „zu viel Text"), im Tooltip vorn.
      assert_no_selector ".stack-spine", text: I18n.t("hilfe.arten.task")
      assert_match(/\A#{I18n.t("hilfe.arten.task")} · /, find(".stack-spine")["title"])
    end
    v = versatz("task:#{@task.id}")
    assert_in_delta 0, v[0], 1, "Spine-Symbol auf der Namenszeile"
    assert_in_delta 0, v[1], 1, "Kopier-Knopf auf der Werkzeugzeile"

    # R2: Eine Wissens-Card nennt ihre Unterart, nicht „Wissenseintrag".
    person = "[data-uuid='#{@person.uuid}']"
    assert_selector "#{person} .stack-spine[data-top-upgraded]", wait: 15
    assert_selector "#{person} [data-card-art]", text: I18n.t("knowledge.item_types.person")
    v = versatz(@person.uuid)
    assert_in_delta 0, v[0], 1, "Spine-Symbol auf der Namenszeile (Person)"
    assert_in_delta 0, v[1], 1, "Kopier-Knopf auf der Werkzeugzeile (Person)"
  end

  test "Liste: Name oben in der Werkzeugleiste, Listenkopf einzeilig" do
    visit "/tasks?stack=list:tasks"

    liste = "[data-uuid='list:tasks']"
    assert_selector "#{liste} .stack-spine[data-top-upgraded]", wait: 15
    within(liste) do
      assert_selector "[data-ui-label='Card-Werkzeugleiste'] [data-card-art]", text: I18n.t("nav.tasks")
      # Der Listenkopf trägt Titel und Symbol nicht mehr — nur noch die eine
      # Zeile mit Zähler, Suche, Steuerung.
      kopf = find("[data-ui-label^='Listen-Kopf']")
      assert_equal 1, kopf.all(":scope > div", minimum: 1).size
      assert_no_selector "[data-ui-label^='Listen-Kopf'] .font-semibold", text: I18n.t("nav.tasks")
    end
    v = versatz("list:tasks")
    assert_in_delta 0, v[0], 1, "Spine-Symbol auf der Namenszeile (Liste)"
    assert_in_delta 0, v[1], 1, "Kopier-Knopf auf der Werkzeugzeile (Liste)"
  end
end
