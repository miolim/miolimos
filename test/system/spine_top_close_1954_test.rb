require "application_system_test_case"

# #1954 (Hans, zweite Runde): „Das Schließen-Kreuz bei Topic-Karten ist immer
# noch kleiner … Ich denke, es liegt an dem Projekt-Icon, das ja nur ein Punkt
# ist und dass sich das Kreuz beim Einblenden an der Punktgröße orientiert."
#
# Genau so war es. #289 verwandelt das OBERSTE Symbol jedes Rückens per JS in
# einen Schließen-Knopf: Das Symbol bleibt, darüber liegt ein Kreuz mit
# `absolute inset-0` — es erbt also die Größe dessen, was darunter liegt. Bei
# der Themen-Card ist das der 12-px-Farbpunkt; gemessen 12×21 statt 20×20.
class SpineTopClose1954Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Topic Task Actor KnowledgeItem].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    @topic = create_topic(creator: @hans, name: "Kreuzthema")
    @task  = Task.create!(title: "Kreuzaufgabe", creator: @hans, status: "open")
    TaskTopic.create!(task: @task, topic: @topic, position: 1)
  end

  def kreuz(uuid)
    page.evaluate_script(<<~JS)
      (() => {
        const k = document.querySelector("article[data-uuid='#{uuid}'] .spine-top-close");
        if (!k) return null;
        const b = k.getBoundingClientRect();
        return [ Math.round(b.width), Math.round(b.height) ];
      })()
    JS
  end

  test "#1954: das Kreuz oben im Ruecken ist auf jeder Karte gleich gross" do
    visit "/topics/#{@topic.slug}?stack=#{CGI.escape("list:topic:#{@topic.slug},task:#{@task.id}")}"
    assert_selector "article[data-uuid='task:#{@task.id}']", wait: 15
    sleep 1.2   # #289 baut die Knöpfe nach dem Rendern ein

    thema   = kreuz("list:topic:#{@topic.slug}")
    aufgabe = kreuz("task:#{@task.id}")
    assert thema,   "die Themen-Card traegt keinen Schliessen-Knopf oben im Ruecken"
    assert aufgabe, "die Aufgaben-Card traegt keinen Schliessen-Knopf oben im Ruecken"

    # Der Punkt der Themen-Card ist 12 px breit — der Knopf darf nicht mit ihm
    # schrumpfen.
    assert_operator thema[0], :>=, 20, "zu schmal: #{thema.inspect}"
    assert_operator thema[1], :>=, 20, "zu niedrig: #{thema.inspect}"
    assert_equal aufgabe, thema, "beide Karten muessen dasselbe Mass haben"
  end
end
