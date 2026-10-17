require "application_system_test_case"

# #1853 Punkt 2 (Hans): „Außerdem soll es bitte einen weiteren Toggle-Button
# geben, der zwischen ‚Alle' und ‚Stack' umschaltet. Mit Stack sieht man nur
# die Aufgaben, die im Stack sind."
#
# Der Modus kommt vom Server, das Ausblenden macht der Browser — nur er weiß,
# welche Cards offen sind. Diese Naht lässt sich nur hier prüfen: Die reine
# Entscheidung je Zeile deckt test/javascript/listen_filter.test.js ab, das
# Merken test/integration/listen_einstellungen_1853_test.rb.
class StapelUmschalter1853Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Topic Task Actor].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    @thema  = create_topic(creator: @hans, name: "Umschaltthema")
    @drin   = aufgabe("IM STAPEL", 1)
    @draus  = aufgabe("NICHT IM STAPEL", 2)
  end

  def aufgabe(titel, position)
    task = Task.create!(title: titel, creator: @hans, assignee: @hans, status: "open")
    TaskTopic.create!(task: task, topic: @thema, position: position)
    task
  end

  # Welche Aufgabenzeilen sind wirklich zu sehen? Über die Klasse, die der
  # Controller setzt — `display: none !important` steht in application.css.
  def sichtbare_zeilen
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("li[id^='task_row_']")]
        .filter(li => !li.classList.contains("list-search-hidden"))
        .map(li => li.dataset.stackUuid)
    JS
  end

  def oeffne(zusatz = "")
    visit "/topics/#{@thema.slug}?stack=#{CGI.escape("list:topic:#{@thema.slug},task:#{@drin.id}")}#{zusatz}"
    assert_selector "#blade_stack_container .stack-card[data-uuid='task:#{@drin.id}']", wait: 15
    assert_selector "li[id^='task_row_']", wait: 10
  end

  # `trigger("click")` statt `click_on`: Im Stapel überlappen die Karten
  # (#1851) — ein echter Klick landet sonst auf der Karte davor, und Cuprite
  # meldet MouseEventFailed. Gegriffen wird über `data-ui-icon`, die Kennung
  # aus dem Bedienelement-Katalog, nicht über den Text: „Alle" steht auch an
  # den beiden Nachbar-Umschaltern.
  def umschalten
    find("[data-ui-icon='thema_stapel_umschalten']", match: :first).trigger("click")
  end

  test "Stack zeigt nur die Aufgaben, deren Card offen ist" do
    oeffne
    assert_equal ["task:#{@drin.id}", "task:#{@draus.id}"].sort, sichtbare_zeilen.sort,
                 "ohne den Modus sind alle Zeilen da"

    umschalten
    assert_selector "[data-list-search-stack-only-value='true']", wait: 10
    # `visible: :all`, denn die Zeile IST unsichtbar — das ist die Aussage.
    assert_selector "li#task_row_#{@draus.id}.list-search-hidden", visible: :all, wait: 10
    assert_equal ["task:#{@drin.id}"], sichtbare_zeilen

    # Und zurück: derselbe Knopf, jetzt mit dem anderen Namen.
    umschalten
    assert_no_selector "[data-list-search-stack-only-value='true']", wait: 10
    assert_equal 2, sichtbare_zeilen.size
  end

  # Punkt 1 im Browser: Der Modus übersteht den Seitenaufruf, bei dem der
  # Stapel neu aufgebaut wird (und auf dem vorher jede Einstellung verfiel).
  test "der Modus uebersteht den Stapel-Wiederaufbau" do
    oeffne("&stack_only=1")
    assert_selector "[data-list-search-stack-only-value='true']", wait: 10
    assert_equal ["task:#{@drin.id}"], sichtbare_zeilen

    oeffne
    assert_selector "[data-list-search-stack-only-value='true']", wait: 10
    assert_equal ["task:#{@drin.id}"], sichtbare_zeilen,
                 "gemerkt, obwohl die Adresse den Modus nicht nennt"
  end

  # Schließt man die Card, verschwindet ihre Zeile aus der Liste — der
  # MutationObserver auf dem Stapel zieht nach.
  test "eine geschlossene Card faellt aus der Liste" do
    oeffne("&stack_only=1")
    assert_equal ["task:#{@drin.id}"], sichtbare_zeilen

    page.execute_script(<<~JS)
      document.querySelector(".stack-card[data-uuid='task:#{@drin.id}']").remove()
    JS
    assert_selector "li#task_row_#{@drin.id}.list-search-hidden", visible: :all, wait: 10
    assert_empty sichtbare_zeilen
  end
end
