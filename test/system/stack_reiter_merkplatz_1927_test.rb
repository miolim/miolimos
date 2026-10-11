require "application_system_test_case"

# #1927 (Hans): „Wir hatten vor Kurzem das Problem mit Wissenskarten; jetzt
# habe ich es hier … mit der Aufgaben-Card. Wenn ich den Stack wieder aufrufe,
# ist die Card weg."
#
# Seine Regel dazu: „definierend ist nur die Card, nicht der Reiter. Der Stack
# ändert sich ja auch nicht, wenn ich die Reiter wechsle. Das heißt: Egal, mit
# welchem Reiter die Topic-Card aufgerufen wird, es wird immer derselbe
# Card-Stack wiederhergestellt."
#
# Gemessen war der Fehler: Der Merkplatz je Liste wurde MIT Reiter geschrieben
# und OHNE gelesen — er traf nie, und der gemeinsame Pfad-Schlüssel wurde von
# jedem Reiter überschrieben (Rest von #1918).
class StackReiterMerkplatz1927Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Topic Task KnowledgeItem Actor Source].each { |rt| grant(@hans, rt, %w[read create update delete]) }
    login_as(@hans)

    # Der Agenten-Reiter (#1920) existiert nur mit zuständigem Agenten.
    @agent = AgentActor.create!(name: "Merkbauer", email: "mb-#{SecureRandom.hex(3)}@t.local",
                                active: true, description: "Probe")
    @thema = create_topic(creator: @hans, name: "Merkthema")
    @thema.update!(default_agent: @agent)

    @aufgabe = Task.create!(title: "Merkaufgabe", creator: @hans, assignee: @agent, status: "open")
    TaskTopic.create!(task: @aufgabe, topic: @thema, position: 1)
  end

  def cards
    page.evaluate_script(
      "[...document.querySelectorAll('#blade_stack_container .stack-card')].map(c => c.dataset.uuid)"
    )
  end

  def oeffne(stack = nil)
    visit(stack ? "/topics/#{@thema.slug}?stack=#{CGI.escape(stack)}" : "/topics/#{@thema.slug}")
    assert_selector "#blade_stack_container .stack-card", wait: 15
    sleep 1.5   # Merkplatz-Schreiben und Wiederherstellen laufen nach dem Connect
  end

  test "#1927: derselbe Stapel, egal mit welchem Reiter die Card aufgerufen wird" do
    agent_liste = "list:topic:#{@thema.slug}:agent"
    wissen      = "list:topic:#{@thema.slug}:knowledge"
    karte       = "task:#{@aufgabe.id}"

    # 1. Agenten-Reiter mit der Aufgaben-Card — so, wie Hans ihn verlässt.
    oeffne("#{agent_liste},#{karte}")
    assert_equal [ agent_liste, karte ], cards

    # 2. Wissens-Reiter ausdrücklich aufgerufen: SEIN Reiter bleibt stehen,
    #    der Stapel ist derselbe. Genau hier ging die Card bisher verloren.
    oeffne(wissen)
    assert_equal [ wissen, karte ], cards,
                 "der Reiter wechselt, der Stapel nicht"

    # 3. Ohne Reiter wieder aufgerufen: der gemerkte Reiter samt Stapel.
    oeffne
    assert_equal [ wissen, karte ], cards

    # 4. Und wieder über den Agenten-Reiter — die Card ist weiterhin da.
    oeffne(agent_liste)
    assert_equal [ agent_liste, karte ], cards
  end

  # Die Zusage aus #1918 bleibt: Ohne Reiter aufgerufen kommt der zuletzt
  # benutzte Reiter zurück, nicht bloß der Vorgabe-Reiter.
  test "#1927: ohne Reiter aufgerufen kommt der zuletzt benutzte zurueck" do
    agent_liste = "list:topic:#{@thema.slug}:agent"
    oeffne("#{agent_liste},task:#{@aufgabe.id}")

    oeffne
    assert_equal [ agent_liste, "task:#{@aufgabe.id}" ], cards
  end
end
