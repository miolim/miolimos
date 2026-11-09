require "application_system_test_case"

# #2279 (Hans): Ein Aufzählungspunkt („- ") direkt unter einem Absatz machte
# im Editor den Absatz samt Strich zur Überschrift (Setext). Die Anzeige
# (Redcarpet) macht daraus eine Liste — der Editor soll dasselbe zeigen.
# Prüfgröße: Überschriften stehen im Editor größer (MIOLIM_HIGHLIGHT_STYLE,
# heading1 1.5em / heading2 1.3em); kein Zeichen darf größer sein als die
# Grundschrift. Gegenprobe: eine echte `#`-Überschrift wird weiterhin groß.
class Cm6Setext2279Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "Task", %w[read create update])
    grant(@hans, "KnowledgeItem", %w[read create update])
    grant(@hans, "Topic", %w[read])
    @task = Task.create!(title: "Setext-Test", creator: @hans, assignee: @hans)
    login_as(@hans)
  end

  GROESSTE_SCHRIFT = <<~JS.freeze
    (() => {
      const c = document.querySelector("form[action*='/replies'] .cm-content")
      const basis = parseFloat(getComputedStyle(c).fontSize)
      const max = Math.max(...[...c.querySelectorAll("*")].map(e => parseFloat(getComputedStyle(e).fontSize)))
      return max / basis
    })()
  JS

  test "Aufzaehlungspunkt unter einem Absatz macht keine Ueberschrift" do
    visit "/tasks/#{@task.id}"
    form = find("form[data-controller~='dirty-warn'][action*='/replies']", wait: 10)
    editor = within(form) { find(".cm-content", wait: 10) }

    editor.send_keys("Absatz", :enter, "- ")
    assert_in_delta 1.0, page.evaluate_script(GROESSTE_SCHRIFT), 0.01,
                    "„Absatz“ + „- “ darf im Editor nicht als Überschrift erscheinen"

    editor.send_keys("Punkt", :enter, :enter, "# Echte Überschrift")
    assert_operator page.evaluate_script(GROESSTE_SCHRIFT), :>, 1.2,
                    "Eine #-Überschrift muss weiterhin groß erscheinen"
  end
end
