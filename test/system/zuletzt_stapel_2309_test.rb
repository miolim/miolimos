require "application_system_test_case"

# #2846 (aus immoOS #2309; Hans dort): „Wenn ich zu einem Zuletzt-geöffnet-Stack
# zurückkehre, wird nur die Eingangskarte geöffnet, nicht der Stack in dem
# Zustand, wie ich ihn verlassen habe (mit den geöffneten Cards)."
class ZuletztStapel2309Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Topic KnowledgeItem].each { |res| grant(@hans, res, %w[read]) }
    grant(@hans, "Actor", %w[read update])
    @a = Task.create!(title: "Eingang 2309", creator: @hans, assignee: @hans)
    @b = Task.create!(title: "Daneben 2309", creator: @hans, assignee: @hans)
    ActorView.create!(actor: @hans, viewable_type: "Task", viewable_id: @a.id.to_s,
                      viewed_at: 1.minute.ago, duration_ms: 5000)
    @hans.update_preferences(
      "sidebar_recent_lists" => { "c0ffee00" => { "art" => "task", "anzahl" => 5 } },
      "sidebar_layout" => { "pinned" => "recent:c0ffee00", "scroll" => "", "hidden" => "" }
    )
    login_as(@hans)
  end

  test "der Zuletzt-Eintrag öffnet den Stapel, wie er verlassen wurde" do
    visit "/dashboard?stack=task:#{@a.id},task:#{@b.id}"
    assert_selector "article[data-uuid='task:#{@b.id}']", wait: 15

    # Woanders hin — dort steht nur die Aufgabenliste.
    visit "/tasks?stack=list:tasks"
    assert_selector "article[data-uuid='list:tasks']", wait: 15
    assert_no_selector "article[data-uuid='task:#{@b.id}']"

    eintrag = find("aside turbo-frame[data-zuletzt-liste] a", text: @a.title, wait: 10)
    eintrag.hover
    eintrag.click

    assert_selector "article[data-uuid='task:#{@a.id}']", wait: 15
    assert_selector "article[data-uuid='task:#{@b.id}']", wait: 15
  end
end
