require "application_system_test_case"

# #2290 (Hans): „Ältere Antworten (2) | einklappen | Texte anzeigen" — „Texte
# anzeigen" klappt die Texte der gerade sichtbaren Antworten auf, „einklappen"
# setzt sie (und den Stapel) zurück.
class AntwortenTexte2290Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
  end

  def aufgabe_mit(anzahl)
    task = Task.create!(title: "Texte-Probe #{anzahl}", creator: @hans, assignee: @hans, status: :open)
    antworten = (1..anzahl).map do |i|
      r = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: "Text der Antwort #{i}",
                           topics: [], contacts: [], tags: [])
      r.update_columns(title: nil, parent_type: "Task", parent_id_int: task.id, published_at: (anzahl - i).minutes.ago)
      r
    end
    [task, antworten]
  end

  def zustand(task)
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("#task_replies_list_#{task.id} > li[id^=reply_]")]
        .map(li => li.hidden ? "weg" : (li.dataset.collapsed === "false" ? "offen" : "zu"))
    JS
  end

  def kopf(task) = find("#task_replies_list_#{task.id} [data-antworten-nachruecken-target='kopf']")

  test "Texte anzeigen, aeltere hervorholen, einklappen" do
    task, = aufgabe_mit(4)
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} > li[id^=reply_]", count: 4, visible: :all, wait: 10
    assert_equal %w[weg weg zu offen], zustand(task)
    assert_no_selector "#task_replies_list_#{task.id} [data-antworten-nachruecken-target='einklappen']"

    kopf(task).click_on I18n.t("js.antworten.texte_anzeigen")
    assert_equal %w[weg weg offen offen], zustand(task), "nur die SICHTBAREN klappen auf"
    assert_selector "#task_replies_list_#{task.id} [data-antworten-nachruecken-target='einklappen']"

    kopf(task).find("[data-antworten-nachruecken-target='zaehler']").click
    assert_equal %w[zu zu offen offen], zustand(task)
    kopf(task).click_on I18n.t("js.antworten.texte_anzeigen")
    assert_equal %w[offen offen offen offen], zustand(task)

    kopf(task).find("[data-antworten-nachruecken-target='einklappen']").click
    assert_equal %w[weg weg zu offen], zustand(task), "einklappen setzt Stapel UND Texte zurück"

    # Der Stand überlebt das Neuladen.
    kopf(task).click_on I18n.t("js.antworten.texte_anzeigen")
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} > li[id^=reply_]", count: 4, visible: :all, wait: 10
    assert_equal %w[weg weg offen offen], zustand(task)
  end

  test "schon bei zwei Antworten steht die Zeile mit Texte anzeigen" do
    task, = aufgabe_mit(2)
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} > li[id^=reply_]", count: 2, wait: 10
    assert_no_selector "#task_replies_list_#{task.id} [data-antworten-nachruecken-target='zaehler']"
    kopf(task).click_on I18n.t("js.antworten.texte_anzeigen")
    assert_equal %w[offen offen], zustand(task)
    kopf(task).find("[data-antworten-nachruecken-target='einklappen']", text: I18n.t("js.antworten.texte_einklappen")).click
    assert_equal %w[zu offen], zustand(task)
  end
end
