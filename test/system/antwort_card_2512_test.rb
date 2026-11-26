require "application_system_test_case"

# #2512 (Hans): Antwort in eigener Card neben dem Thread. Grauer Rücken, hängt
# an der Aufgabe (wird von „Klick ersetzt rechts“ nicht verdrängt, wandert beim
# Verschieben mit, geht mit der Aufgabe zu), schließt beim Absenden. Ein
# angefangener Text wandert zwischen Schlitz und Card.
class AntwortCard2512Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update]) }
    @a = Task.create!(title: "Aufgabe A", creator: @hans, assignee: @hans, status: :open)
    @b = Task.create!(title: "Aufgabe B", creator: @hans, assignee: @hans, status: :open)
    login_as(@hans)
    page.driver.resize_window(1800, 900)
    visit "/tasks?stack=list:tasks,task:#{@a.id}"
    assert_selector "#{thread} [data-antwort-in-card]", wait: 10
    # Kein Entwurf aus einem früheren Test.
    page.execute_script("try { localStorage.clear() } catch (e) {}")
  end

  def thread = "[data-uuid='task:#{@a.id}']"
  def karte  = "[data-uuid='antwort:task-#{@a.id}']"

  def uuids
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("#blade_stack_container .stack-card")).map(c => c.dataset.uuid)
    JS
  end

  def aktiv = page.evaluate_script("document.querySelector('#blade_stack_container .stack-card[data-active=\"true\"]')?.dataset.uuid")

  def karte_oeffnen
    find("#{thread} [data-antwort-in-card]").click
    assert_selector "#{karte}[data-haengt-an='task:#{@a.id}'] .cm-content", wait: 10
  end

  def card_oeffnen_von(quelle_uuid, kind, id, art)
    page.execute_script(<<~JS)
      window.dispatchEvent(new CustomEvent("blade-stack:append", { detail: {
        kind: #{kind.to_json}, id: #{id.to_json}, oeffnen: #{art.to_json},
        quelleId: document.querySelector("[data-uuid='#{quelle_uuid}']").id } }))
    JS
  end

  test "öffnen, grauer Rücken, Schlitz weicht dem Hinweis; Absenden schließt und gibt den Fokus zurück" do
    karte_oeffnen
    assert_equal ["list:tasks", "task:#{@a.id}", "antwort:task-#{@a.id}"], uuids
    # Grauer Rücken (slate-200 bzw. fokussiert slate-400) — nach dem Farbübergang.
    grau = ["rgb(226, 232, 240)", "rgb(148, 163, 184)"]
    farbe = -> { page.evaluate_script("getComputedStyle(document.querySelector(\"#{karte} .stack-spine\")).backgroundColor") }
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet, farbe.call unless grau.include?(farbe.call) }
    assert_no_selector "#{thread} [data-antwort-schlitz] .cm-content", visible: true
    assert_selector "#{thread} [data-antwort-ausgelagert]", visible: true

    within(karte) do
      find(".cm-content").send_keys("Lange Antwort aus der Card")
      find("button[type=submit][value='']", wait: 5).click
    end
    assert_no_selector karte, wait: 10
    within(thread) { assert_selector "li[id^='reply_']", text: "Lange Antwort aus der Card", wait: 10 }
    assert_equal "task:#{@a.id}", aktiv
    assert_selector "#{thread} [data-antwort-schlitz] .cm-content", visible: true
    assert_equal "", find("#{thread} [data-antwort-schlitz] .cm-content").text.strip
    assert_equal ["Lange Antwort aus der Card"],
                 KnowledgeItem.replies.where(parent_type: "Task", parent_id_int: @a.id).map { |r| r.body.strip }
  end

  test "Entwurf wandert: Schlitz → Card → (✕) → Schlitz" do
    find("#{thread} [data-antwort-schlitz] .cm-content", wait: 10).send_keys("Angefangen im Schlitz")
    karte_oeffnen
    within(karte) { assert_selector ".cm-content", text: "Angefangen im Schlitz", wait: 5 }
    within(karte) { find(".cm-content").send_keys(" und weiter in der Card") }
    accept_confirm { find("#{karte} [data-action~='click->blade-stack#closeCard']", match: :first).click }
    assert_no_selector karte, wait: 10
    assert_selector "#{thread} [data-antwort-schlitz] .cm-content",
                    text: "Angefangen im Schlitz und weiter in der Card", visible: true, wait: 5
  end

  test "Klick ersetzt rechts überspringt die Antwort-Card; Aufgabe schließen nimmt sie mit" do
    karte_oeffnen
    card_oeffnen_von("task:#{@a.id}", "task", @b.id.to_s, "ersetzen")
    assert_selector "[data-uuid='task:#{@b.id}']", wait: 10
    assert_equal ["list:tasks", "task:#{@a.id}", "antwort:task-#{@a.id}", "task:#{@b.id}"], uuids

    find("#{thread} .stack-spine").click
    assert_selector "#{thread}[data-active='true']", wait: 5
    page.execute_script("document.activeElement?.blur()")
    find("body").send_keys("g", "c")
    assert_no_selector thread, wait: 10
    assert_no_selector karte, wait: 10
  end

  test "Strg+Umschalt+Pfeil verschiebt Aufgabe und Antwort-Card zusammen" do
    karte_oeffnen
    find("#{thread} .stack-spine").click
    assert_selector "#{thread}[data-active='true']", wait: 5
    page.execute_script("document.activeElement?.blur()")
    find("body").send_keys([:control, :shift, :left])
    assert_equal ["task:#{@a.id}", "antwort:task-#{@a.id}", "list:tasks"], uuids
  end
end
