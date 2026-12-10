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
    # „g t" direkt an <body> schicken statt über die Tastatur: die Tastatur
    # tippt dorthin, wo der Fokus steht, und eine gerade aufgehende Card
    # holt ihn sich per requestAnimationFrame — auch nach einem blur()
    # (in der CI rot, #2842). Geprüft wird hier die Vorlage, nicht der Fokus.
    page.execute_script(<<~JS)
      for (const key of ["g", "t"]) document.body.dispatchEvent(new KeyboardEvent("keydown", { key, bubbles: true }))
    JS
    find("input#quick_create_task_title", wait: 5)
  end

  test "nach einer Aufgabe aus der Vorlage hat die nächste keine Beschreibung" do
    feld = slot_oeffnen
    # send_keys statt fill_in: Cuprites fill_in schickt am Ende ein künstliches
    # blur, der Picker blendet die Liste 150 ms später aus — kam die Antwort
    # der Vorschlags-Anfrage schneller, war sie wieder weg (#2842, gemessen).
    feld.send_keys("Xyz")
    find("[data-task-template-picker-target='list'] li", text: "Xyz Vorlage", wait: 5)
    page.execute_script(<<~JS)
      document.querySelector("[data-task-template-picker-target='list'] li")
        .dispatchEvent(new MouseEvent("mousedown", { bubbles: true }))
    JS
    assert_equal "aus der Vorlage", find("#quick_create_task_description", visible: false).value
    find("input#quick_create_task_title").send_keys(:enter)
    assert_no_selector "[data-quick-create-target='slot'][data-slot='task']:not(.hidden)", wait: 5
    erste = Task.find_by!(title: "Xyz Vorlage")
    assert_equal "aus der Vorlage", erste.description
    # Die Anlage hängt die neue Aufgabe als Card an den Stapel. Erst wenn sie
    # steht, das zweite „g t" schicken (in der CI scheiterte genau dieses
    # zweite Öffnen, #2842).
    assert_selector "[data-uuid='task:#{erste.id}']", wait: 10

    assert_equal "", find("#quick_create_task_description", visible: false).value
    feld = slot_oeffnen
    feld.send_keys("Ohne Vorlage")
    find("input#quick_create_task_title").send_keys(:enter)
    assert_no_selector "[data-quick-create-target='slot'][data-slot='task']:not(.hidden)", wait: 5
    assert Task.exists?(title: "Ohne Vorlage")
    assert_equal "", Task.find_by!(title: "Ohne Vorlage").description.to_s
  end
end
