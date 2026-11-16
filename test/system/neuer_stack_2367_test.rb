require "application_system_test_case"

# #2367 (Hans): Umschalt+Klick-Menü → „In neuem Stack öffnen", ganz unten im
# Menü. Ist das Ziel eine Liste mit gemerktem Stapel, kommt dieser Stapel
# („bitte den gemerkten Stack aufrufen, nicht neu bauen").
class NeuerStack2367Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    grant(@hans, "Task", %w[read create update])
    @a, @b, @c = %w[A B C].map { |n| Task.create!(title: "Neu-Stack #{n}", creator: @hans, assignee: @hans, status: :open) }
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  def uuids
    page.evaluate_script(%{Array.from(document.querySelectorAll("#blade_stack_container .stack-card")).map(c => c.dataset.uuid)})
  end

  def neu_waehlen
    assert_selector "#blade_open_menu", wait: 5
    knoepfe = all("#blade_open_menu button").map { |b| b["data-open-art"] }
    assert_equal "neu", knoepfe.last, "der Eintrag steht ganz unten"
    find("#blade_open_menu button[data-open-art='neu']").click
  end

  test "eine Card: der neue Stack besteht nur aus ihr, der alte geht in den Verlauf" do
    visit "/tasks?stack=list:tasks,task:#{@a.id}"
    assert_selector ".stack-card[data-uuid='task:#{@a.id}']", wait: 10
    find("#blade_stack_container [data-blade-link-id-value='#{@b.id}']", match: :first, wait: 10).click(:shift)
    neu_waehlen
    assert_selector ".stack-card[data-uuid='task:#{@b.id}']", wait: 10
    assert_no_selector ".stack-card[data-uuid='list:tasks']", wait: 5
    assert_equal [ "task:#{@b.id}" ], uuids
    assert_equal "task:#{@b.id}", URI.decode_www_form_component(URI(current_url).query.to_s).delete_prefix("stack=")
    verlauf = page.evaluate_script(%{localStorage.getItem("stack.history.list:tasks")}).to_s
    assert_includes verlauf, "task:#{@a.id}", "der alte Stack liegt im Verlauf seines Anfangs"
  end

  test "eine Liste mit gemerktem Stapel: der Stapel kommt" do
    visit "/tasks?stack=task:#{@c.id}"
    assert_selector ".stack-card[data-uuid='task:#{@c.id}']", wait: 10
    page.execute_script(%{sessionStorage.setItem("stack./tasks@list:tasks", "list:tasks,task:#{@a.id}")})
    find("aside a[data-blade-link-kind-value='list'][data-blade-link-id-value='tasks']", match: :first, wait: 10).click(:shift)
    neu_waehlen
    assert_selector ".stack-card[data-uuid='task:#{@a.id}']", wait: 10
    assert_equal [ "list:tasks", "task:#{@a.id}" ], uuids
  end
end
