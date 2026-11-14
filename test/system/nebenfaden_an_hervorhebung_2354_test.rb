require "application_system_test_case"

# #2354 (Hans): „nachträglich einen Nebenfaden an einer Hervorhebung starten"
# — Rechtsklick auf eine bestehende Markierung → Faden-Icon im Kontextmenü →
# unter dem Absatz öffnet sich der Faden an genau dieser Markierung.
class NebenfadenAnHervorhebung2354Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Hervorhebungs-Probe", creator: @hans, assignee: @hans, status: :open,
                         description: "Oben ein ==gelb|markiertes Wort==^abcd2354 in der Beschreibung.\n\nUnten.\n")
    @antwort = FileProxy.create(actor: @hans, title: "R", item_type: :reply,
                                content: "Erster Absatz.\n\nHier steht ==gelb|die Stelle==^beef2354 der Antwort.\n\nLetzter Absatz.",
                                topics: [], contacts: [], tags: [])
    @antwort.update_columns(title: nil, parent_type: "Task", parent_id_int: @task.id,
                            published_at: 1.minute.ago, created_at: 1.minute.ago)
  end

  def faden_icon = "button[data-action='thread-mark']"

  def faden_an(anker, text)
    find("mark[id='#{anker}']", wait: 10).right_click
    find(faden_icon, visible: true, wait: 5).click
    zeile = find("[data-stelle-faden='#{anker}']", wait: 10)
    within(zeile) do
      find(".cm-content", wait: 10).send_keys(text)
      find("button[type=submit][value='']").click
    end
    # Auf die gezeichnete Antwort warten, nicht auf den Text im Editor.
    assert_selector "[data-stelle-faden='#{anker}'] [id^='reply_']", text: text, wait: 10
  end

  test "Faden an einer bestehenden Markierung in einer Antwort" do
    visit "/tasks?stack=task:#{@task.id}"
    faden_an("beef2354", "Wie ist die Stelle gemeint?")
    # Zeile direkt unter dem Absatz mit der Markierung.
    assert page.evaluate_script(%{document.querySelector("[data-stelle-faden='beef2354']").previousElementSibling.querySelector("mark[id='beef2354']") !== null})
    neu = KnowledgeItem.replies.find_by(parent_type: "KnowledgeItem", parent_uuid: @antwort.uuid, bezug_anker: "beef2354")
    assert neu, "Antwort hängt an der Markierung der Antwort"
    assert_equal "Wie ist die Stelle gemeint?", neu.body.strip
  end

  test "Faden an einer bestehenden Markierung der Beschreibung" do
    visit "/tasks?stack=task:#{@task.id}"
    faden_an("abcd2354", "Und das Wort?")
    neu = KnowledgeItem.replies.find_by(parent_type: "Task", parent_id_int: @task.id, bezug_anker: "abcd2354")
    assert neu, "Antwort hängt an der Markierung der Beschreibung"
  end

  test "ohne Markierung kein Faden-Icon" do
    visit "/tasks?stack=task:#{@task.id}"
    find(".markdown-body p", text: "Letzter Absatz.", wait: 10).right_click
    assert_no_selector faden_icon, visible: true
  end
end
