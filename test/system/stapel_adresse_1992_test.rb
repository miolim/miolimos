require "application_system_test_case"

# #1992 V1 (Hans): „Wenn der Stack einmal geladen ist … wenn ich jetzt zu
# anderen Stacks wechsele und dann in dieser Sitzung zu diesem Stack zurück
# komme, kann er dann schneller geladen werden?"
#
# Der Eintrag in der Seitenleiste zeigte auf den nackten Pfad. Verlassen hatte
# man die Liste aber unter `?stack=…` — zwei verschiedene Adressen, also konnte
# nichts wiederverwendet werden, und der Server lieferte nur die Einstiegs-Card.
# Seit #1992 schreibt der Klick den gemerkten Stapel in die Adresse.
#
# Die reine Rechnung prüft test/javascript/stapel_adresse_1992.test.js; hier
# läuft der Weg im Browser — inklusive der Frage, ob die umgeschriebene
# Adresse die Navigation auch wirklich erreicht.
class StapelAdresse1992Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Topic Task Actor KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    @thema   = create_topic(creator: @hans, name: "Adressthema")
    @aufgabe = Task.create!(title: "Mitgemerkte Aufgabe", creator: @hans, assignee: @hans, status: "open")
    TaskTopic.create!(task: @aufgabe, topic: @thema, position: 1)
  end

  def karten
    page.evaluate_script(
      "[...document.querySelectorAll('#blade_stack_container .stack-card')].map(c => c.dataset.uuid)"
    )
  end

  # Geprüft am Aufgaben-Eintrag der Seitenleiste: Er ist für jeden Nutzer da
  # (die Themen-Zeilen hängen an „zuletzt geöffnet"), und die Mechanik ist
  # dieselbe — der Eintrag nennt eine Liste, der Merkplatz hängt an ihr.
  test "der Listen-Eintrag nimmt den gemerkten Stapel in die Adresse mit" do
    liste = "list:tasks"
    karte = "task:#{@aufgabe.id}"

    # 1. Stapel aufbauen — damit wird er gemerkt.
    visit "/tasks?stack=#{CGI.escape("#{liste},#{karte}")}"
    assert_selector "#blade_stack_container .stack-card[data-uuid='#{karte}']", wait: 15
    sleep 1.5   # der Merkplatz wird nach dem Connect geschrieben

    # 2. Woanders hingehen.
    visit "/dashboard"
    assert_selector "#blade_stack_container", wait: 15

    # 3. Zurück über die Seitenleiste. Der Eintrag selbst nennt nur den Pfad;
    #    umgeschrieben wird er im Klick.
    eintrag = find("aside a[href='/tasks']", match: :first)
    assert_equal "/tasks", eintrag[:href].sub(%r{\Ahttps?://[^/]+}, ""),
                 "der Eintrag im HTML nennt weiterhin nur den Pfad"

    # Der ENTSCHEIDENDE Nachweis: Kam die Karte schon mit der Seite, oder hat
    # der Client sie nachgeholt? „Die Adresse trägt ?stack=" allein beweist
    # nichts — die schreibt der Stapel nach dem Wiederherstellen ohnehin
    # selbst. Gezählt wird deshalb, ob nach dem Klick noch Karten-Anfragen
    # über die Leitung gehen. Turbo bleibt im selben Dokument, die Zählung
    # läuft also durch.
    vorher = kartenanfragen
    eintrag.click

    assert_selector "#blade_stack_container .stack-card[data-uuid='#{karte}']", wait: 15
    assert_includes page.current_url, "stack=", "die Adresse trägt den gemerkten Stapel"
    assert_equal [ liste, karte ], karten
    assert_equal vorher, kartenanfragen,
                 "die Karten kamen mit der Seite — keine Nachladerunde mehr"
  end

  # Gegenprobe: Ohne gemerkten Stand darf der Eintrag NICHTS mitbringen.
  # Ohne diesen Fall hieße der Test oben nur „irgendwas hat funktioniert" —
  # er muss zeigen, dass es der Merkplatz ist.
  test "ohne gemerkten Stand bleibt es beim nackten Pfad" do
    visit "/tasks?stack=#{CGI.escape("list:tasks,task:#{@aufgabe.id}")}"
    assert_selector "#blade_stack_container .stack-card[data-uuid='task:#{@aufgabe.id}']", wait: 15
    sleep 1.5
    page.execute_script("try { sessionStorage.clear(); localStorage.clear() } catch (e) {}")

    visit "/dashboard"
    assert_selector "#blade_stack_container", wait: 15
    find("aside a[href='/tasks']", match: :first).click

    assert_selector "#blade_stack_container .stack-card[data-uuid='list:tasks']", wait: 15
    assert_equal [ "list:tasks" ], karten, "nur die Einstiegsliste, keine Karte"
    assert_not_includes page.current_url, "task%3A#{@aufgabe.id}"
  end

  # #1992 (Hans: „Verlaufs-Behälter bitte nachziehen"): Eine Themen-Card hatte
  # drei Verläufe — `list:topic:x`, `…:agent`, `…:knowledge`. Der Stapel
  # schreibt seinen Behälter in ein data-Attribut (der Verlaufs-Drawer liest
  # ihn dort), deshalb lässt sich das ohne Blick in die Innereien prüfen.
  # #1992 V2: Die Adresse steht schon beim Zeigen - nur dann holt Turbos
  # Vorab-Laden (Hover) die richtige Seite. Gemessen im Browser: Karte
  # sichtbar nach 414 ms, wenn die Adresse erst im Klick entsteht, gegen
  # 230 ms, wenn sie beim Zeigen schon steht.
  test "beim Zeigen steht der Stapel schon in der Adresse" do
    liste = "list:tasks"
    karte = "task:#{@aufgabe.id}"
    visit "/tasks?stack=#{CGI.escape("#{liste},#{karte}")}"
    assert_selector "#blade_stack_container .stack-card[data-uuid='#{karte}']", wait: 15
    sleep 1.5

    visit "/dashboard"
    assert_selector "#blade_stack_container", wait: 15

    find("aside a[href='/tasks']", match: :first).hover
    assert_selector "aside a[href^='/tasks?stack=']", wait: 5
    # Der urspruengliche Pfad bleibt stehen - die Adresse wird bei jedem
    # Zeigen neu daraus gerechnet, damit sie nicht veraltet.
    assert_equal "/tasks", page.evaluate_script(
      %q{document.querySelector("aside a[href^='/tasks?stack=']").dataset.bladeLinkPfad}
    )
  end

  test "der Verlauf haengt an der Card, nicht am Reiter" do
    behaelter = "stack.history.list:topic:#{@thema.slug}"
    visit "/topics/#{@thema.slug}"
    assert_selector "#blade_stack_container .stack-card", wait: 15
    assert_equal behaelter, verlaufsbehaelter

    # Reiter wechseln — die Card bleibt dieselbe, der Behälter also auch.
    find("a[data-topic-tabs-url-param*='tab=knowledge']", match: :first).click
    assert_selector ".stack-card[data-uuid='list:topic:#{@thema.slug}:knowledge']", wait: 15
    assert_equal behaelter, verlaufsbehaelter, "der Reiter definiert den Stapel nicht (#1927)"
  end

  def verlaufsbehaelter
    page.evaluate_script(
      %q{document.getElementById("blade_stack_container").closest("[data-controller~='blade-stack']").dataset.bladeStackHistoryStorageKeyValue}
    )
  end

  # Anfragen auf Karten-Endpunkte (…/card, …/list_card) seit dem Seitenstart.
  def kartenanfragen
    page.evaluate_script(
      %q{performance.getEntriesByType("resource").filter(function (e) { return e.name.indexOf("/card") > -1 || e.name.indexOf("/list_card") > -1 }).length}
    )
  end
end
