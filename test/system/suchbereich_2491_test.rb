require "application_system_test_case"

# #2491 (Hans): Umschalter im Suchschlitz — Alles, aktuelles Projekt, Stack.
# Im Browser geprüft wird, was nur dort entsteht: Der Client liest aus dem
# Stack, was angeboten wird, schaltet per Klick und Tab um, zeigt die Marke im
# Feld, öffnet die Ergebnis-Card mit Bereich und springt bei Stack-Treffern
# zur offenen Card.
class Suchbereich2491Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Communication Topic].each { |r| grant(@hans, r, %w[read create update delete]) }
    @projekt = Topic.create!(name: "Projekt Umschalter", slug: "umschalter-#{SecureRandom.hex(3)}", creator: @hans, status: :active)
    @drin    = Task.create!(creator: @hans, title: "Schalterprobe drin", description: "Hier steht Kaminkehrer im Text.", status: :open)
    @draus   = Task.create!(creator: @hans, title: "Schalterprobe draussen", status: :open)
    TaskTopic.create!(task: @drin, topic: @projekt)
    login_as(@hans)
  end

  def suchen(text)
    assert_selector "[data-such-bereit]", wait: 10
    fill_in "q", with: text
  end

  def bereich_aktiv(art) = assert_selector("#search_results [data-such-bereich='#{art}'][aria-pressed='true']", wait: 5)

  test "Projekt-Card vorn: umschalten per Klick und Tab, Marke im Feld, neue Suche beginnt bei alles" do
    visit "/topics?stack=list:topic:#{@projekt.slug},task:#{@drin.id}"
    assert_selector "article.stack-card[data-uuid='task:#{@drin.id}']", wait: 10
    suchen "Schalterprobe"

    within "#search_results" do
      assert_selector "[data-such-bereich]", count: 3, wait: 5
      assert_text "Schalterprobe draussen"
    end
    bereich_aktiv "alles"
    assert_no_selector "[data-such-feld='marke']", visible: true

    find("#search_results [data-such-bereich='projekt']").click
    bereich_aktiv "projekt"
    within("#search_results") { assert_no_text "Schalterprobe draussen" }
    assert_selector "[data-such-feld='marke']", text: "in Projekt Umschalter", wait: 5
    assert_equal "Schalterprobe", find_field("q").value, "der Suchtext bleibt beim Umschalten stehen"

    # Tab: reihum weiter zu Stack, dann zu Alles; Umschalt+Tab zurück.
    find_field("q").send_keys(:tab)
    bereich_aktiv "stack"
    assert_selector "[data-such-feld='marke']", text: "im Stack", wait: 5
    find_field("q").send_keys(:tab)
    bereich_aktiv "alles"
    find_field("q").send_keys([:shift, :tab])
    bereich_aktiv "stack"

    # Feld leeren und neu tippen: wieder „alles“. Mit echten Tasten — ein
    # gesetzter leerer Wert löst im Testbrowser kein input-Ereignis aus.
    find_field("q").send_keys([:control, "a"], :backspace)
    assert_no_selector "#search_results [data-such-bereich]", wait: 5
    fill_in "q", with: "Schalterprobe"
    bereich_aktiv "alles"
    within("#search_results") { assert_text "Schalterprobe draussen" }
  end

  test "ohne Projekt-Card vorn gibt es nur Alles und Stack; ohne Einzel-Card gar keinen Umschalter" do
    visit "/tasks?stack=list:tasks,task:#{@draus.id}"
    assert_selector "article.stack-card[data-uuid='task:#{@draus.id}']", wait: 10
    suchen "Schalterprobe"
    assert_selector "#search_results [data-such-bereich]", count: 2, wait: 5
    assert_no_selector "#search_results [data-such-bereich='projekt']"

    # Nur eine Listen-Card: nichts, worauf sich „Stack“ beziehen könnte.
    # Bewusst eine ANDERE Liste — die Aufgabenliste merkt sich ihren Stack
    # und holt die Aufgabe von eben nach dem Laden wieder dazu (im Browser
    # gesehen), dann gäbe es zu Recht wieder „Stack“.
    visit "/topics"
    assert_selector "article.stack-card[data-uuid^='list:']", wait: 10
    assert_no_selector "article.stack-card:not([data-uuid^='list:'])"
    suchen "Schalterprobe"
    assert_selector "#search_results", text: "Schalterprobe drin", wait: 5
    assert_no_selector "#search_results [data-such-bereich]"
  end

  test "Enter oeffnet die Ergebnis-Card mit dem Bereich im Titel" do
    visit "/topics?stack=list:topic:#{@projekt.slug}"
    assert_selector "article.stack-card[data-uuid='list:topic:#{@projekt.slug}']", wait: 10
    suchen "Schalterprobe"
    find("#search_results [data-such-bereich='projekt']", wait: 5).click
    bereich_aktiv "projekt"
    find_field("q").send_keys(:enter)

    payload = SearchQuery.encode_payload("Schalterprobe", "p:#{@projekt.slug}")
    card = find("article.stack-card[data-uuid='list:search:#{payload}']", wait: 10)
    within(card) { assert_selector "[data-such-bereich-marke]", text: "in Projekt Umschalter" }
    assert_equal "", find_field("q").value
  end

  test "Stack-Treffer springt zur offenen Card und hebt die Fundstelle hervor" do
    visit "/tasks?stack=list:tasks,task:#{@drin.id},task:#{@draus.id}"
    assert_selector "article.stack-card[data-uuid='task:#{@draus.id}']", wait: 10
    suchen "Kaminkehrer"
    find("#search_results [data-such-bereich='stack']", wait: 5).click
    bereich_aktiv "stack"
    within("#search_results") { assert_selector "a[data-such-karte='task:#{@drin.id}']", count: 1 }
    find("#search_results a[data-such-karte='task:#{@drin.id}']").click

    # Keine zweite Card, und die Fundstelle ist markiert.
    assert_selector "article.stack-card[data-uuid='task:#{@drin.id}']", count: 1, wait: 5
    markiert = nil
    20.times do
      markiert = page.evaluate_script("(window.CSS && CSS.highlights && CSS.highlights.get('suchtreffer')?.size) || 0")
      break if markiert.to_i.positive?
      sleep 0.1
    end
    assert_operator markiert.to_i, :>=, 1, "der Suchbegriff sollte in der offenen Card hervorgehoben sein"
    in_karte = page.evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector("article.stack-card[data-uuid='task:#{@drin.id}']")
        return [...CSS.highlights.get('suchtreffer')].every(r => card.contains(r.startContainer))
      })()
    JS
    assert in_karte, "die Hervorhebung liegt in der Ziel-Card"
  end
end
