require "application_system_test_case"

# #2628 (Hans): Aufgaben-Liste — Kopier-Knopf am Rücken, eindeutig benannte
# Abschnitts-Knöpfe, und die Vorschlagsliste bleibt nach dem Anlegen nicht stehen.
class AufgabenListe2628Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Topic KnowledgeItem TaskTemplate].each { |rt| grant(@hans, rt, %w[read create update]) }
    TaskTemplate.create!(title: "Abc Vorlage", description: "aus der Vorlage")
    login_as(@hans)
    page.driver.resize_window(1600, 900)
    visit "/tasks?stack=list:tasks"
    assert_selector "#tasks_section_inbox", wait: 10
  end

  def liste = "[data-uuid='list:tasks']"

  test "Rücken der Aufgaben-Liste hat den Kopier-Knopf" do
    assert_selector "#{liste} .stack-spine .blade-copy"
  end

  test "Abschnitts-Knöpfe tragen jeder den eigenen Namen" do
    knoepfe = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("#{liste} [data-ui-icon='aufgaben_abschnitt_klappen']"))
        .map(b => [b.dataset.i18nKey, b.getAttribute("title")])
    JS
    schluessel = knoepfe.map(&:first)
    assert_equal schluessel.uniq.size, schluessel.size, knoepfe.inspect
    assert_includes schluessel, "tasks.sections.inbox"
    assert knoepfe.all? { |_, titel| titel.include?("„") }, knoepfe.inspect
  end

  # Wettlauf: Die Vorschlags-Antwort kommt erst NACH dem Absenden an und
  # öffnete die Liste wieder.
  test "verspätete Vorschläge öffnen die Liste nach dem Anlegen nicht wieder" do
    page.execute_script(<<~JS)
      const orig = window.fetch
      window.__gestartet = 0; window.__angekommen = 0
      window.fetch = (u, o) => {
        if (!String(u).includes("/task_templates/suggest")) return orig(u, o)
        window.__gestartet++
        return new Promise(r => setTimeout(r, 800)).then(() => orig(u, o))
          .then(x => { setTimeout(() => window.__angekommen++, 50); return x })
      }
    JS
    feld = find("#section_quickadd_inbox_none_title")
    feld.click
    feld.send_keys("Abc")   # trifft die Vorlage — die Antwort ist nicht leer
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet unless page.evaluate_script("window.__gestartet") >= 1 }
    find("#section_quickadd_inbox_none_title").send_keys(:enter)
    assert_selector "#tasks_section_inbox li", text: "Abc", wait: 10
    gestartet = page.evaluate_script("window.__gestartet")
    page.document.synchronize(5) do
      raise Capybara::ExpectationNotMet unless page.evaluate_script("window.__angekommen") >= gestartet
    end
    assert_no_selector "#{liste} [data-task-template-picker-target='list'] li", visible: true
  end
end
