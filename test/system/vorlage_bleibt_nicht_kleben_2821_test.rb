require "application_system_test_case"

# #2821 (Hans): „Wenn man einmal eine Aufgabenvorlage benutzt hat, wird danach
# bei neuen Aufgaben der Vorlagentext immer wieder eingefügt." Die
# Schnellanlage in der Kopfleiste trägt die Beschreibung in einem VERSTECKTEN
# Feld; form.reset() lässt das unberührt.
class VorlageBleibtNichtKleben2821Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task TaskTemplate].each { |rt| grant(@hans, rt, %w[read create update]) }
    TaskTemplate.create!(title: "Xyz Vorlage", description: "aus der Vorlage")
    login_as(@hans)
  end

  def slot_oeffnen
    assert_selector "[data-quick-create-bereit]", wait: 10
    page.execute_script("document.activeElement?.blur()")   # Kürzel greift nicht in einem Feld
    page.driver.browser.keyboard.type("g", "t")
    find("input#quick_create_task_title", wait: 5)
  end

  test "nach einer Aufgabe aus der Vorlage hat die nächste keine Beschreibung" do
    feld = slot_oeffnen
    feld.fill_in(with: "Xyz")
    find("[data-task-template-picker-target='list'] li", text: "Xyz Vorlage", wait: 5)
    page.execute_script(<<~JS)
      document.querySelector("[data-task-template-picker-target='list'] li")
        .dispatchEvent(new MouseEvent("mousedown", { bubbles: true }))
    JS
    assert_equal "aus der Vorlage", find("#quick_create_task_description", visible: false).value
    find("input#quick_create_task_title").send_keys(:enter)
    assert_no_selector "[data-quick-create-target='slot'][data-slot='task']:not(.hidden)", wait: 5
    assert_equal "aus der Vorlage", Task.find_by!(title: "Xyz Vorlage").description

    assert_equal "", find("#quick_create_task_description", visible: false).value
    feld = slot_oeffnen
    feld.fill_in(with: "Ohne Vorlage")
    feld.send_keys(:escape)
    find("input#quick_create_task_title").send_keys(:enter)
    assert_no_selector "[data-quick-create-target='slot'][data-slot='task']:not(.hidden)", wait: 5
    assert Task.exists?(title: "Ohne Vorlage")
    assert_equal "", Task.find_by!(title: "Ohne Vorlage").description.to_s
  end
end
