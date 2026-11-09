require "application_system_test_case"

# #1161: Das Topbar-Suchfeld leerte sich beim Tippen von selbst. Ursache:
# Seit #1109 sitzt der quick-create-Controller auf dem ganzen <header>;
# sein turbo:submit-end-Handler resettete jedes erfolgreiche Form im
# Header — also auch das Suchformular nach jeder debounced Submission.
# Die Treffer (Frame ausserhalb des Headers) blieben dabei stehen.
class TopbarSearchTest < ApplicationSystemTestCase
  test "Suchfeld behaelt den getippten Text, wenn Treffer eintreffen" do
    hans = create_human
    grant(hans, "Task",          %w[read create update delete])
    grant(hans, "KnowledgeItem", %w[read])
    grant(hans, "Communication", %w[read])
    Task.create!(creator: hans, title: "Migration Datenbank",
                 description: "Wichtig", status: :open)

    login_as(hans)
    fill_in "q", with: "Migration"

    # Debounce (150ms) + Frame-Roundtrip abwarten: erst wenn die Treffer
    # da sind, hat turbo:submit-end gefeuert — genau dann schlug #1161 zu.
    assert_selector "#search_results", text: "Migration Datenbank", wait: 5

    assert_equal "Migration", find_field("q").value,
      "Suchfeld darf nach dem Eintreffen der Treffer nicht geleert werden"
  end

  test "Quick-Create-Slot-Form wird nach Submit weiter geleert und geschlossen" do
    hans = create_human
    grant(hans, "Task", %w[read create update delete])

    login_as(hans)
    # Task-Slot oeffnen (g t — der Shortcut-Weg ist fokus-unabhaengig
    # stabiler als der konfigurierbare Icon-Klick, #1109).
    # #2296: erst wenn der Griff hört — sonst verpufft das „g t" (3 Ausfälle am 09.11.).
    assert_selector "[data-quick-create-bereit]", wait: 10
    page.driver.browser.keyboard.type("g", "t")
    slot_input = find("input#quick_create_task_title", wait: 5)
    slot_input.fill_in(with: "Neue Aufgabe aus Slot")
    slot_input.send_keys(:enter)

    # Nach erfolgreichem Submit: Slot zu (#301) und Form geleert (#318).
    assert_no_selector "[data-quick-create-target='slot'][data-slot='task']:not(.hidden)", wait: 5
    assert Task.exists?(title: "Neue Aufgabe aus Slot"), "Task sollte angelegt sein"
  end

  # #1937 (Hans): „Wenn man eine Suche macht und mit Enter bestätigt, bleibt die
  # Ergebnisliste des Feldes stehen und kann nicht ausgeblendet werden."
  #
  # Gemessen war es ein Wettlauf: Die Antwort auf die letzte Tipp-Anfrage traf
  # 74 ms NACH dem Aufräumen ein und malte die Liste wieder hin. Seitdem gilt:
  # Die Liste gehört zu einer nicht-leeren Eingabe.
  def such_treffer_laenge
    page.evaluate_script("document.getElementById('search_results')?.innerHTML.trim().length ?? -1")
  end

  # Ende-zu-Ende: Card auf, Liste zu, Feld leer. Gegengeprueft — dieser Test
  # allein deckt den WETTLAUF NICHT ab: Mit abgeschalteter Regel bleibt er
  # gruen, weil der Testserver schneller antwortet als das Aufraeumen kommt.
  # Der Waechter darueber ist der naechste Test.
  test "#1937: nach Enter bleibt die Vorschlagsliste geschlossen" do
    hans = create_human
    grant(hans, "Task", %w[read create update delete])
    grant(hans, "KnowledgeItem", %w[read])
    Task.create!(creator: hans, title: "Vorgeschlagener Treffer", status: :open)

    login_as(hans)
    assert_selector "[data-such-bereit]", wait: 10   # #2296
    fill_in "q", with: "Vorgeschlagen"
    # #2296: Am 09.11. kam hier unter Volllast einmal „Keine Treffer für
    # „Vorgeschlagen"" — der Server fand die Aufgabe nicht, obwohl die
    # Volltextsuche sie deterministisch trifft (in der DB geprüft) und der
    # Index ein synchroner Trigger ist. Allein lief der Test 5× grün. Nicht
    # erklärt; Verdacht: die Anfrage lief auf einer anderen DB-Verbindung als
    # die Test-Transaktion. Kommt es wieder, hier ansetzen.
    assert_selector "#search_results", text: "Vorgeschlagener Treffer", wait: 10

    find_field("q").send_keys(:enter)
    # Die Ergebnis-Card oeffnet sich …
    assert_selector "article[data-uuid^='list:search:']", wait: 10
    # … und die Vorschlagsliste ist weg und bleibt weg, auch wenn eine
    # verspaetete Antwort noch eintrifft. #2296: statt 1,5 s zu schlafen,
    # warten, bis der Frame keine Anfrage mehr unterwegs hat (Turbo setzt
    # `busy`, solange geladen wird) — dann ist die verspaetete Antwort da.
    assert_no_selector "#search_results[busy]", wait: 10
    assert_equal 0, such_treffer_laenge, "die Vorschlagsliste muss geschlossen bleiben"
    assert_equal "", find_field("q").value, "das Feld wird beim Anhaengen geleert"
  end

  # DER Waechter: die verspaetete Antwort nachgestellt, unabhaengig von der
  # Laufzeit des Servers. Gegengeprueft — ohne die Regel faellt er um
  # („expected not to find visible css #spaete_antwort, found 1 match").
  test "#1937: eine Antwort bei leerem Feld malt nichts mehr hin" do
    hans = create_human
    grant(hans, "Task", %w[read])
    login_as(hans)
    assert_selector "[data-such-bereit]", wait: 10   # #2296: der Hörer muss hängen

    page.execute_script(<<~JS)
      const frame = document.getElementById("search_results")
      document.querySelector('input[name="q"]').value = ""
      frame.innerHTML = "<div id='spaete_antwort'>Treffer von vorhin</div>"
      frame.dispatchEvent(new CustomEvent("turbo:frame-load", { bubbles: true }))
    JS
    assert_no_selector "#spaete_antwort", wait: 5
  end

  test "#1937: Escape schliesst die Liste, der Suchtext bleibt" do
    hans = create_human
    grant(hans, "Task", %w[read create update delete])
    grant(hans, "KnowledgeItem", %w[read])
    Task.create!(creator: hans, title: "Escape-Treffer", status: :open)

    login_as(hans)
    fill_in "q", with: "Escape"
    assert_selector "#search_results", text: "Escape-Treffer", wait: 5

    find_field("q").send_keys(:escape)
    assert_equal 0, such_treffer_laenge, "Escape muss die Liste schliessen"
    assert_equal "Escape", find_field("q").value,
                 "der Suchtext bleibt stehen — zum Weitertippen"
  end
end
