require "application_system_test_case"

# #2846 (aus immoOS #1977 R1; Hans dort): „Wenn man ein neues Grundstück in der
# Liste auswählt, wird die Liste in der Sidebar nicht automatisch
# aktualisiert." Die Card öffnet sich im Stapel ohne Seitenwechsel; erst der
# view-tracker weiß nach der Schwelle, dass ein Aufruf zählt. Deshalb im Browser.
class ZuletztListeNachladen1977Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Topic KnowledgeItem].each { |res| grant(@hans, res, %w[read]) }
    grant(@hans, "Actor", %w[read update])
    @alt = Task.create!(title: "Alte Aufgabe 1977", creator: @hans, assignee: @hans)
    @neu = Task.create!(title: "Neue Aufgabe 1977", creator: @hans, assignee: @hans)
    ActorView.create!(actor: @hans, viewable_type: "Task", viewable_id: @alt.id.to_s,
                      viewed_at: 5.minutes.ago, duration_ms: 5000)
    @hans.update_preferences(
      "sidebar_recent_lists" => { "c0ffee00" => { "art" => "task", "anzahl" => 5 } },
      "sidebar_layout" => { "pinned" => "recent:c0ffee00", "scroll" => "", "hidden" => "" }
    )
    login_as(@hans)
  end

  test "eine im Stapel geöffnete Aufgabe erscheint ohne Neuladen oben in der Liste" do
    visit "/tasks?stack=task:#{@neu.id}"
    assert_selector "aside turbo-frame[data-zuletzt-liste]", visible: :all
    # Beim Seitenaufbau gab es den Stempel noch nicht. Die Markierung zeigt,
    # dass die Seite danach nicht neu geladen wurde.
    page.execute_script("window.__ohneNeuladen1977 = true")
    # Schwelle des Aufruf-Zählers 3 s, dann Stempel und Nachladen.
    assert_selector "aside turbo-frame[data-zuletzt-liste] a:first-of-type", text: @neu.title, wait: 10
    zeilen = all("aside turbo-frame[data-zuletzt-liste] a", minimum: 2).map(&:text).map(&:strip).reject(&:empty?)
    assert_includes zeilen.first.to_s, @neu.title, "Der neue Aufruf steht oben: #{zeilen.inspect}"
    assert_includes zeilen.join(" "), @alt.title
    assert page.evaluate_script("window.__ohneNeuladen1977 === true"), "Die Seite darf dafür nicht neu laden"
  end
end
