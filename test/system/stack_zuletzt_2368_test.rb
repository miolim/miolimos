require "application_system_test_case"

# #2368 (Hans): „Zuletzt geöffnet" für Stacks. Ein Stack, den man verlässt,
# erscheint in der Seitenleiste mit seiner ersten Card; ein Klick bringt ihn
# auf seiner Seite vollständig zurück.
class StackZuletztLeiste2368Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic Actor].each { |rt| grant(@hans, rt, %w[read create update]) }
    @hans.pruefe_vorlieben(
      "sidebar_recent_lists" => { "abcd2368" => { "art" => "stack", "anzahl" => "5" } },
      "sidebar_layout" => { "pinned" => "recent:abcd2368", "scroll" => "", "hidden" => "" }
    )
    @hans.save!
    login_as(@hans)
    @a = Task.create!(title: "Stapelanfang 2368", creator: @hans, assignee: @hans, status: :open)
    @b = Task.create!(title: "Zweite Card 2368",  creator: @hans, assignee: @hans, status: :open)
  end

  test "verlassener Stack steht in der Leiste und kommt per Klick zurueck" do
    visit "/tasks?stack=task:#{@a.id},task:#{@b.id}"
    assert_selector "article.stack-card[data-uuid='task:#{@b.id}']", wait: 10

    # Verlassen per Turbo-Navigation (wie im Alltag): turbo:before-visit
    # speichert den Stack, der fetch läuft auf der weiterlebenden Seite aus.
    page.execute_script("Turbo.visit('/dashboard')")
    assert_current_path "/dashboard", wait: 10
    # Bereit-Marke ist der Server-Eintrag; die Leiste zeigt ihn beim nächsten Aufruf.
    Timeout.timeout(10) { sleep 0.1 until StackSnapshot.where(actor: @hans, pfad: "/tasks").exists? }
    visit "/dashboard"

    zeile = find("[data-zuletzt-stack] a", text: "Stapelanfang 2368", wait: 10)
    assert_includes zeile.text, "+1"
    zeile.click

    assert_current_path(/\A\/tasks\?stack=/, wait: 10)
    assert_selector "article.stack-card[data-uuid='task:#{@a.id}']", wait: 10
    assert_selector "article.stack-card[data-uuid='task:#{@b.id}']", wait: 10
  end
end
