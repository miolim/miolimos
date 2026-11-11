require "application_system_test_case"

# #2278 R3 (Hans: „Gern A, bitte."): Nebenfrage zu einer markierten Stelle der
# Aufgabenbeschreibung. Text auswählen → „Nebenfrage zu dieser Stelle" →
# unter dem Absatz öffnet sich der Faden → Antwort schreiben → sie steht dort,
# nicht im Hauptstrom, und die Zeile bleibt nach dem Neuladen unter dem Absatz.
class StellenFaden2278Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Stellen-Probe", creator: @hans, assignee: @hans, status: :open,
                         description: "Erster Absatz ohne Bezug.\n\nZweiter Absatz mit dem Zielwort darin.\n\nDritter Absatz.\n")
  end

  def auswaehlen(wort)
    page.execute_script(<<~JS)
      const p = [...document.querySelectorAll(".markdown-body p")].find(p => p.textContent.includes(#{wort.to_json}))
      const node = [...p.childNodes].find(n => n.nodeType === 3 && n.textContent.includes(#{wort.to_json}))
      const i = node.textContent.indexOf(#{wort.to_json})
      const r = document.createRange(); r.setStart(node, i); r.setEnd(node, i + #{wort.length})
      const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r)
      document.dispatchEvent(new Event("selectionchange"))
    JS
  end

  test "Nebenfrage zu einer Stelle der Beschreibung" do
    visit "/tasks?stack=task:#{@task.id}"
    assert_selector ".markdown-body p", text: "Zielwort", wait: 10
    auswaehlen("Zielwort")
    find(".selection-highlight-bar button[title^='#{I18n.t('js.paragraph.nebenfrage_selection')[0, 20]}']").click

    zeile = find("[data-stelle-faden]", wait: 10)
    anker = zeile["data-stelle-faden"]
    assert_match(/\A[a-f0-9]{8}\z/, anker)
    # Die Zeile steht direkt unter dem Absatz mit der Markierung.
    assert page.evaluate_script(%{document.querySelector("[data-stelle-faden]").previousElementSibling.querySelector("mark[id='#{anker}']") !== null})

    within(zeile) do
      find(".cm-content", wait: 10).send_keys("Was ist mit dem Zielwort gemeint?")
      find("button[type=submit][value='']").click
    end
    # #2278: Nicht auf den Satz warten — der steht schon im Editor, bevor die
    # Antwort gespeichert ist (Flattern). Gewartet wird auf die gezeichnete Antwort.
    assert_selector "[data-stelle-faden='#{anker}'] [id^='reply_']", text: "Was ist mit dem Zielwort gemeint?", wait: 10

    antwort = KnowledgeItem.replies.find_by(parent_type: "Task", parent_id_int: @task.id, bezug_anker: anker)
    assert antwort, "Antwort hängt an der Stelle"
    assert antwort.published_at
    assert_empty KnowledgeItem.replies_for(@task), "nicht im Hauptstrom"

    # Nach dem Neuladen zeichnet der Server die Zeile selbst — mit Zahl.
    visit "/tasks?stack=task:#{@task.id}"
    assert_selector "[data-stelle-faden='#{anker}'] #stelle_zahl_task-#{@task.id}_#{anker}", text: "· 1", wait: 10
    assert page.evaluate_script(%{document.querySelector("[data-stelle-faden='#{anker}']").previousElementSibling.textContent.includes("Zweiter Absatz")})

    # #2278 (Startpunkt klarer): Der Fadenkopf zitiert die markierte Stelle,
    # und Kopf und Markierung leuchten gegenseitig auf.
    zeile = find("[data-stelle-faden='#{anker}']")
    assert_includes zeile.text, I18n.t("shared.reply.stellen_faden_zu", zitat: "Zielwort")
    zeile.hover
    assert_selector "mark[id='#{anker}'].stelle-leuchtet", wait: 5
    find("mark[id='#{anker}']").hover
    assert_selector "[data-stelle-faden='#{anker}'].faden-leuchtet", wait: 5
    assert_no_selector "mark[id='#{anker}'].stelle-leuchtet"
  end

  test "Nebenfrage zu einer Stelle in einer Antwort" do
    antwort = FileProxy.create(actor: @hans, title: "R", item_type: :reply,
                               content: "Eine Antwort mit dem Kernsatz darin.\n", topics: [], contacts: [], tags: [])
    antwort.update_columns(title: nil, parent_type: "Task", parent_id_int: @task.id)
    antwort.update!(published_at: Time.current)

    visit "/tasks?stack=task:#{@task.id}"
    assert_selector "#reply_#{antwort.uuid} .markdown-body p", text: "Kernsatz", wait: 10
    auswaehlen("Kernsatz")
    find(".selection-highlight-bar button[title^='#{I18n.t('js.paragraph.nebenfrage_selection')[0, 20]}']").click

    zeile = find("#reply_#{antwort.uuid} [data-stelle-faden]", wait: 10)
    anker = zeile["data-stelle-faden"]
    within(zeile) do
      find(".cm-content", wait: 10).send_keys("Und der Kernsatz?")
      find("button[type=submit][value='']").click
    end
    # #2278: Nicht auf den Satz warten — der steht schon im Editor, bevor die
    # Antwort gespeichert ist (Flattern). Gewartet wird auf die gezeichnete Antwort.
    assert_selector "[data-stelle-faden='#{anker}'] [id^='reply_']", text: "Und der Kernsatz?", wait: 10
    neu = KnowledgeItem.replies.find_by(parent_type: "KnowledgeItem", parent_uuid: antwort.uuid, bezug_anker: anker)
    assert neu, "Antwort hängt an der Stelle in der Antwort"
    assert_equal @task, neu.faden_aufgabe
  end
end
