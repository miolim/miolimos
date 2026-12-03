require "application_system_test_case"

# #2290 (Hans): „Texte anzeigen" klappt die Texte der gerade sichtbaren
# Antworten auf. #2699: Einklappen über das Chevron, Text-Schalter rechts.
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

  def drehung(task)
    page.evaluate_script(%{document.querySelector("#task_replies_list_#{task.id} [data-antworten-nachruecken-target='chevron']").style.transform})
  end

  def beschriftung(task) = kopf(task).find("[data-antworten-nachruecken-target='beschriftung']").text

  # #2699 (Hans): Das Chevron schaltet durch (waagrecht → senkrecht → waagrecht,
  # halb unten nach Nachruecken); „Texte einklappen | Texte ausklappen" rechts.
  test "Texte ausklappen, Chevron schaltet durch, Texte einklappen" do
    task, = aufgabe_mit(4)
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} > li[id^=reply_]", count: 4, visible: :all, wait: 10
    assert_equal %w[weg weg zu offen], zustand(task)
    assert_equal "", drehung(task)
    assert_equal I18n.t("js.antworten.aeltere", count: 2), beschriftung(task)

    kopf(task).click_on I18n.t("js.antworten.texte_ausklappen")
    assert_equal %w[weg weg offen offen], zustand(task), "nur die SICHTBAREN klappen auf"
    assert_equal "", drehung(task)

    # Halb: die aelteste sichtbare von Hand zu- und wieder aufklappen → rueckt nach.
    vorletzte = all("#task_replies_list_#{task.id} > li[id^=reply_]", visible: :all)[2]
    2.times { vorletzte.find("[data-ui-icon='antwort_klappen']", match: :first).click }
    assert_equal %w[weg zu offen offen], zustand(task)
    assert_equal "rotate(45deg)", drehung(task)
    assert_equal I18n.t("js.antworten.aeltere", count: 1), beschriftung(task)

    kopf(task).find("[data-antworten-nachruecken-target='zaehler']").click
    assert_equal %w[zu zu offen offen], zustand(task)
    assert_equal "rotate(90deg)", drehung(task)
    assert_equal I18n.t("js.antworten.aeltere_alle"), beschriftung(task), "alle heraus: ohne Zahl"

    kopf(task).click_on I18n.t("js.antworten.texte_einklappen")
    assert_equal %w[zu zu zu offen], zustand(task), "Texte zu, Karten bleiben"

    kopf(task).click_on I18n.t("js.antworten.texte_ausklappen")
    kopf(task).find("[data-antworten-nachruecken-target='zaehler']").click
    assert_equal %w[weg weg zu offen], zustand(task), "zurueck auf zu setzt Stapel UND Texte zurueck"
    assert_equal "", drehung(task)

    # Der Stand überlebt das Neuladen.
    kopf(task).click_on I18n.t("js.antworten.texte_ausklappen")
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} > li[id^=reply_]", count: 4, visible: :all, wait: 10
    assert_equal %w[weg weg offen offen], zustand(task)
    assert_equal "", drehung(task)
  end

  test "schon bei zwei Antworten steht die Zeile mit den Text-Schaltern" do
    task, = aufgabe_mit(2)
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} > li[id^=reply_]", count: 2, wait: 10
    assert_no_selector "#task_replies_list_#{task.id} [data-antworten-nachruecken-target='zaehler']"
    kopf(task).click_on I18n.t("js.antworten.texte_ausklappen")
    assert_equal %w[offen offen], zustand(task)
    kopf(task).click_on I18n.t("js.antworten.texte_einklappen")
    assert_equal %w[zu offen], zustand(task)
  end

  # #2290 R2 (Hans): Abstand oben = unten, und die Zeile klebt mit der
  # Antworten-Titelzeile (direkt darunter), auch nach dem Scrollen.
  test "Zeile klebt unter der Titelzeile, Abstand oben gleich unten" do
    task, antworten = aufgabe_mit(6)
    antworten.each { |r| r.update_columns(body: (["#{r.body.strip} Fuelltext."] * 30).join("\n\n")) }
    visit "/tasks?stack=task:#{task.id}"
    assert_selector "#task_replies_list_#{task.id} [data-antworten-nachruecken-target='kopf']", wait: 10
    lage = lambda do
      page.evaluate_script(<<~JS)
        (() => { const kopf = document.querySelector("#task_replies_list_#{task.id} [data-antworten-nachruecken-target='kopf']");
          const hdr = document.querySelector("#task_replies_#{task.id} > div.sticky");
          const text = kopf.querySelector("[data-antworten-nachruecken-target='beschriftung']").getBoundingClientRect();
          const k = kopf.getBoundingClientRect(), h = hdr.getBoundingClientRect();
          return [Math.round(k.top - h.bottom), Math.round(text.top - k.top), Math.round(k.bottom - text.bottom)] })()
      JS
    end
    abstand, oben, unten = lage.call
    assert_in_delta 0, abstand, 1
    assert_in_delta oben, unten, 2, "Abstand oben (#{oben}) und unten (#{unten}) gleich"
    page.execute_script(%{document.querySelector("#task_replies_#{task.id}").closest(".overflow-y-auto").scrollTop = 1500})
    sleep 0.3
    assert_in_delta 0, lage.call.first, 1, "nach dem Scrollen direkt unter der Titelzeile"
  end
end
