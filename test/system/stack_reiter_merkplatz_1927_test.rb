require "application_system_test_case"

# #1927 (Hans): „Wir hatten vor Kurzem das Problem mit Wissenskarten; jetzt
# habe ich es hier … mit der Aufgaben-Card. Wenn ich den Stack wieder aufrufe,
# ist die Card weg."
#
# Gemessen an seiner Adresse: Geschrieben wurde der Merkplatz je Liste unter der
# Kennung MIT Reiter, gelesen unter der OHNE — er traf nie. Es zählte nur der
# gemeinsame Pfad-Schlüssel, um den sich alle Reiter desselben Themas stritten:
# wer zuletzt da war, überschrieb den Stapel des anderen (Rest von #1918).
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

  def oeffne(stack)
    visit "/topics/#{@thema.slug}?stack=#{CGI.escape(stack)}"
    assert_selector "#blade_stack_container .stack-card", wait: 15
    sleep 1.2   # Merkplatz-Schreiben + etwaiger Restore laufen nach dem Connect
  end

  test "#1927: ein Besuch im anderen Reiter loescht den Stapel des ersten nicht" do
    agent_liste = "list:topic:#{@thema.slug}:agent"
    wissen      = "list:topic:#{@thema.slug}:knowledge"

    # 1. Agenten-Reiter mit der Aufgaben-Card — so, wie Hans ihn verlässt.
    oeffne("#{agent_liste},task:#{@aufgabe.id}")
    assert_equal [ agent_liste, "task:#{@aufgabe.id}" ], cards

    # 2. EIN Besuch im Wissens-Reiter. Genau hier ging der Stapel verloren.
    oeffne(wissen)
    assert_equal [ wissen ], cards

    # 3. Agenten-Reiter wieder aufgerufen: die Aufgaben-Card muss zurückkommen.
    oeffne(agent_liste)
    assert_equal [ agent_liste, "task:#{@aufgabe.id}" ], cards,
                 "der Stapel des Agenten-Reiters muss den Reiterwechsel ueberleben"
  end

  # Und die Zusage aus #1918 bleibt: Ohne Reiter aufgerufen kommt der ZULETZT
  # benutzte Reiter samt seinen Cards zurück, nicht nur der Vorgabe-Reiter.
  test "#1927: ohne Reiter aufgerufen kommt der zuletzt benutzte zurueck" do
    agent_liste = "list:topic:#{@thema.slug}:agent"
    oeffne("#{agent_liste},task:#{@aufgabe.id}")

    visit "/topics/#{@thema.slug}"
    assert_selector "#blade_stack_container .stack-card", wait: 15
    sleep 1.5
    assert_equal [ agent_liste, "task:#{@aufgabe.id}" ], cards
  end
end
