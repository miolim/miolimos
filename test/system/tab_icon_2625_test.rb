require "application_system_test_case"

# #2625 (Hans): Das Browsertab-Icon folgt dem Stack-Start — Topic als
# farbiges Quadrat mit Anfangsbuchstaben, Aufgaben als Kästchen mit Häkchen.
class TabIcon2625Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task Topic KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update]) }
    @topic = Topic.create!(name: "Gedankenpalast", slug: "palast-#{SecureRandom.hex(3)}", color: "#712cf2", creator: @hans)
    login_as(@hans)
    page.driver.resize_window(1600, 900)
  end

  def href = page.evaluate_script("document.querySelector(\"link[rel='icon']\").getAttribute('href')")
  def art  = page.evaluate_script("document.documentElement.dataset.tabIcon")

  def warte_auf(wert)
    page.document.synchronize(10) { raise Capybara::ExpectationNotMet, art.inspect unless art == wert }
  end

  test "Topic vorne: Quadrat in der Topic-Farbe mit G" do
    visit "/tasks?stack=list:topic:#{@topic.slug}"
    warte_auf "topic"
    svg = URI.decode_www_form_component(href.delete_prefix("data:image/svg+xml;charset=utf-8,"))
    assert_includes svg, %(fill="#712cf2")
    assert_includes svg, ">G</text>"
  end

  test "Aufgabenliste vorne: Kästchen mit Häkchen; Wechsel des Stack-Starts zieht nach" do
    visit "/tasks?stack=list:tasks"
    warte_auf "tasks"
    assert_includes URI.decode_www_form_component(href), "M9 11l3 3L22 4"
    # Stack-Start wird zum Topic: Icon folgt.
    page.execute_script(<<~JS)
      const c = document.getElementById("blade_stack_container")
      const a = document.createElement("article")
      a.className = "stack-card"; a.dataset.uuid = "topic:#{@topic.slug}"
      c.prepend(a)
    JS
    warte_auf "topic"
  end
end
