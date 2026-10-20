require "application_system_test_case"

# #2002 (Hans): „Wenn ein Agent auf eine Aufgabe geantwortet hat, ist das
# Schließen-Kreuz im Spine deaktiviert: bei Mouse-over erscheint es gar nicht
# erst. Erst nach einem Reload der gesamten Seite ist es wieder aktiv."
#
# Der Verdacht, den dieser Test nachstellt: Nicht die Antwort selbst ersetzt
# den Spine, sondern der Lauf des Agenten drumherum — er setzt den
# WIP-Marker und nimmt ihn wieder weg, und JEDE dieser Änderungen morpht
# `#task_spine_<id>` (#892/#1175). Das Hover-X ist aber nichts, was der
# Server rendert: Es wird im Browser angebaut (#289) und vom Morph wieder
# weggeräumt. Angebaut wird es nur, wenn eine ganze Card dazukommt oder
# verschwindet — nach einem Morph also nie wieder.
#
# Nachgestellt wird mit genau dem Mittel, das der Broadcast benutzt: ein
# turbo-stream mit method="morph" auf denselben Spine, befüllt mit dem
# frischen Server-HTML derselben Card.
class SpineKreuzNachMorph2002Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Topic Task Actor KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)
    @aufgabe = Task.create!(title: "Morphaufgabe", creator: @hans, assignee: @hans, status: "open")
  end

  def kreuz_da?
    page.evaluate_script(
      %Q{!!document.querySelector("#task_spine_#{@aufgabe.id} .spine-top-close")}
    )
  end

  # Holt das Card-HTML frisch vom Server und schiebt den Spine daraus als
  # Morph-Stream hinein — dasselbe, was Task::LiveBroadcasts tut.
  def spine_morphen
    page.execute_script(<<~JS)
      window.__fertig = false
      fetch("/tasks/#{@aufgabe.id}/card", { headers: { Accept: "text/html" } })
        .then(r => r.text())
        .then(html => {
          const tpl = document.createElement("template")
          tpl.innerHTML = html.trim()
          const frischerSpine = tpl.content.querySelector("#task_spine_#{@aufgabe.id}")
          const stream = document.createElement("turbo-stream")
          stream.setAttribute("action", "replace")
          stream.setAttribute("method", "morph")
          stream.setAttribute("targets", "#task_spine_#{@aufgabe.id}")
          const inhalt = document.createElement("template")
          inhalt.innerHTML = frischerSpine.outerHTML
          stream.appendChild(inhalt)
          document.body.appendChild(stream)
          window.__fertig = true
        })
    JS
    Timeout.timeout(10) { sleep 0.1 until page.evaluate_script("window.__fertig") }
    sleep 0.5
  end

  # Derselbe Morph raeumt auch den Instanz-Zaehler weg (#320) — er wird
  # ebenfalls im Browser angebaut. Zwei Instanzen derselben Aufgabe, damit es
  # ihn ueberhaupt gibt.
  test "auch der Instanz-Zaehler ueberlebt den Morph" do
    visit "/tasks?stack=#{CGI.escape("list:tasks,task:#{@aufgabe.id},task:#{@aufgabe.id}")}"
    assert_selector ".stack-card[data-uuid='task:#{@aufgabe.id}']", minimum: 2, wait: 15
    assert_selector "#task_spine_#{@aufgabe.id} .stack-instance-counter", wait: 10

    spine_morphen

    assert_selector "#task_spine_#{@aufgabe.id} .stack-instance-counter", wait: 10
  end

  test "das Schliessen-Kreuz ueberlebt einen Spine-Morph" do
    visit "/tasks?stack=#{CGI.escape("list:tasks,task:#{@aufgabe.id}")}"
    assert_selector ".stack-card[data-uuid='task:#{@aufgabe.id}']", wait: 15
    assert kreuz_da?, "vor dem Morph ist das Kreuz da"

    spine_morphen

    # Der Merker am Spine gehoert dazu: Faellt er weg, ohne dass neu
    # angebaut wird, ist das Kreuz fuer immer fort (so war der Fehler).
    assert_equal "1", page.evaluate_script(
      %Q{String(document.querySelector("#task_spine_#{@aufgabe.id}")?.dataset.topUpgraded)}
    )
    assert kreuz_da?, "nach dem Morph muss es wieder da sein"
  end
end
