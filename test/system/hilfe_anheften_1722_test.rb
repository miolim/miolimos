require "application_system_test_case"

# #2847 (aus immoOS #1722 übernommen; Hans dort): „Mit aktiviertem Icon wird
# die Hilfecard immer rechts als letzte Card angezeigt und zeigt immer die
# Hilfe zu dieser letzten Inhaltscard an. Die Hilfecard ist also sozusagen
# immer das Ende des Stacks." a) gilt je Browser-Tab, b) ohne Erklärung steht
# ein Hinweis da.
class HilfeAnheften1722Test < ApplicationSystemTestCase
  setup do
    @hans = create_human(name: "Hans Muster")
    %w[KnowledgeItem Communication HelpCard Task].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    @aufgabe = create_task(creator: @hans, title: "Beispielaufgabe")
    HelpCard.create!(key: "list:tasks", program_body: "Die Aufgabenliste.")
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  def karten = page.evaluate_script("[...document.querySelectorAll('article.stack-card')].map((k) => k.dataset.uuid)")

  def anheften
    find("article.stack-card[data-uuid^='help:'] [data-ui-icon='hilfe_anheften']").click
    assert_selector "[data-ui-icon='hilfe_anheften'].text-rose-600", wait: 5
  end

  def assert_hilfe_am_ende(uuid)
    assert_selector "article.stack-card[data-uuid='#{uuid}']:last-of-type", wait: 10
    assert_equal uuid, karten.last, "die Hilfe ist das Ende des Stacks: #{karten.inspect}"
  end

  test "#1722: angeheftet bleibt die Hilfe rechts und erklärt die neue Card — auch nach einem Listenklick" do
    visit "/tasks?stack=list:tasks,help:list:tasks"
    assert_selector "article.stack-card[data-uuid='help:list:tasks']", wait: 20
    anheften

    # Klick in die Listen-Zeile ersetzt alles rechts der Liste — außer der
    # angehefteten Hilfe.
    find("article.stack-card[data-uuid='list:tasks'] [data-blade-link-kind-value='task'][data-blade-link-id-value='#{@aufgabe.id}']",
         match: :first).click
    assert_selector "article.stack-card[data-uuid='task:#{@aufgabe.id}']", wait: 10
    assert_hilfe_am_ende "help:task"
    assert_selector "[data-ui-icon='hilfe_anheften'].text-rose-600", wait: 5
    # b) Zur Aufgabe gibt es noch keine Erklärung.
    assert_selector "article.stack-card[data-uuid='help:task'] [data-keine-hilfe]"
  end

  test "#1722: eine angehängte Card schiebt sich vor die angeheftete Hilfe, die Hilfe folgt" do
    erika = FileProxy.create(actor: @hans, title: "Erika Beispiel", item_type: :person, content: "")
    mail = Communication.create!(direction: "inbound", subject: "Testpost", external_id: "anheften-#{SecureRandom.hex(4)}")
    CommunicationMention.create!(communication: mail, mentioned: erika, role: CommunicationMention::ROLES.first)
    HelpCard.create!(key: "ki.master_data", program_body: "Die Stammdaten.")

    visit "/knowledge_items?stack=#{erika.uuid},help:ki.master_data"
    assert_selector "article.stack-card[data-uuid='help:ki.master_data']", wait: 20
    anheften

    # Reiterwechsel der letzten Inhalts-Card: die Hilfe zieht mit.
    find("article.stack-card[data-uuid='#{erika.uuid}'] [data-simple-tabs-target='tab'][data-name='communication']").click
    assert_hilfe_am_ende "help:ki.communication"

    # Die E-Mail öffnet sich am Ende des Stapels — die Hilfe rückt dahinter.
    find("article.stack-card[data-uuid='#{erika.uuid}'] a[data-communication-id='#{mail.id}']").click
    assert_selector "article.stack-card[data-uuid='communication:#{mail.id}']", wait: 10
    assert_hilfe_am_ende "help:communication"
  end

  test "#1722: Schließen der Hilfe beendet den Modus" do
    visit "/tasks?stack=list:tasks,help:list:tasks"
    assert_selector "article.stack-card[data-uuid='help:list:tasks']", wait: 20
    anheften
    assert_equal "1", page.evaluate_script("sessionStorage.getItem('hilfe-angeheftet')")

    # Der Schließen-Knopf der Werkzeugleiste (der erste Treffer steht im Rücken).
    all("article.stack-card[data-uuid='help:list:tasks'] [data-ui-icon='karte_schliessen']").last.click
    assert_no_selector "article.stack-card[data-uuid^='help:']", wait: 10
    find("article.stack-card[data-uuid='list:tasks'] [data-blade-link-kind-value='task'][data-blade-link-id-value='#{@aufgabe.id}']",
         match: :first).click
    assert_selector "article.stack-card[data-uuid='task:#{@aufgabe.id}']", wait: 10
    assert_no_selector "article.stack-card[data-uuid^='help:']"
    assert_nil page.evaluate_script("sessionStorage.getItem('hilfe-angeheftet')"), "Schließen = aus"
  end
end
