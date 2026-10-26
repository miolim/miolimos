require "test_helper"

# #2085 (Hans): In der Schnellanlage für Aufgaben soll ganz links ein
# Bot-Symbol stehen, das nur erscheint — und dann vorausgewählt ist —, wenn
# im Stack ein Thema mit hinterlegtem Agenten liegt.
#
# Was der Server dafür liefern muss, prüfen diese Tests: Jede Themen-Option
# trägt ihr Kürzel, und den Agenten nur dann, wenn es ihn gibt UND er aktiv
# ist. Die Entscheidung, welches Thema gilt, liegt im Browser (Stapel) und
# ist als reine Funktion in test/javascript/quickadd_bot_preset.test.js
# geprüft.
class QuickaddBotPreset2085Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2085-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @agent = AgentActor.create!(name: "bauer-#{SecureRandom.hex(3)}", description: "baut",
                                email: "b-#{SecureRandom.hex(3)}@t.local", active: true)
    @mit   = create_topic(creator: @hans, name: "Mit Agent")
    @ohne  = create_topic(creator: @hans, name: "Ohne Agent")
    @mit.update!(default_agent: @agent)
  end

  # Auf dem Dashboard gibt es mehrere Auswahlfelder mit Themen (Massen-
  # bearbeitung, Karten). Darum erst das Feld der Schnellanlage heraus-
  # schneiden und nur darin suchen — sonst prueft der Test ein fremdes
  # Markup und wird gruen oder rot aus dem falschen Grund.
  def schnellanlage_themenfeld(body)
    feld = body[/<select[^>]*name="topic_id"[^>]*task-quickadd-prefs-target="topic".*?<\/select>/m]
    feld || body[/<select[^>]*task-quickadd-prefs-target="topic"[^>]*>.*?<\/select>/m]
  end

  def option_fuer(body, topic)
    feld = schnellanlage_themenfeld(body)
    assert feld, "Themenfeld der Schnellanlage nicht gefunden"
    feld[/<option[^>]*value="#{topic.id}"[^>]*>/]
  end

  test "jede Themen-Option traegt ihr Kuerzel" do
    get "/dashboard"
    assert_response :ok
    assert_includes option_fuer(@response.body, @mit),  %(data-slug="#{@mit.slug}")
    assert_includes option_fuer(@response.body, @ohne), %(data-slug="#{@ohne.slug}")
  end

  test "nur das Thema mit Agent traegt den Agenten" do
    get "/dashboard"
    mit = option_fuer(@response.body, @mit)
    assert_includes mit, %(data-agent-id="#{@agent.id}")
    assert_includes mit, %(data-agent-name="#{@agent.name}")

    ohne = option_fuer(@response.body, @ohne)
    assert_not_includes ohne, "data-agent-id",
                        "ein Thema ohne Agenten darf keinen anbieten"
  end

  # Hans' Antwort auf meine Rückfrage 4: Ein abgeschalteter Agent soll gar
  # nicht erscheinen — sonst bietet der Knopf Arbeit an jemanden an, der
  # nicht läuft. Seit #2061 gibt es abgeschaltete Agenten wirklich.
  test "ein abgeschalteter Agent zaehlt nicht" do
    @agent.update!(active: false)
    get "/dashboard"
    assert_not_includes option_fuer(@response.body, @mit), "data-agent-id"
  end

  test "der Bot-Knopf ist da, aber verborgen — der Browser zeigt ihn" do
    get "/dashboard"
    knopf = @response.body[/<button[^>]*data-preset="bot"[^>]*>/]
    assert knopf, "Bot-Knopf fehlt im Markup"
    assert_includes knopf, "hidden"
    # Der Pfeil steht im Attribut als `&gt;` (Nokogiri serialisiert neu);
    # der Browser liest daraus wieder `->`. Darum auf den stabilen Teil.
    assert_includes knopf, "task-quickadd-prefs#selectPreset"
  end

  # Der Platzhalter ist der Grund, warum die vier Tier-Symbole nicht
  # springen, wenn der Bot auftaucht oder verschwindet.
  test "der Platz des Bots bleibt frei, auch wenn er verborgen ist" do
    get "/dashboard"
    assert_match(/data-task-quickadd-prefs-target="botSlot"/, @response.body)
  end

  test "die Hinweistext-Vorlage steht am Controller-Element" do
    get "/dashboard"
    assert_includes @response.body, "data-task-quickadd-prefs-bot-title-template-value"
    assert_includes @response.body, "%{thema}"
    assert_includes @response.body, "%{agent}"
  end

  test "de und en sind gepflegt" do
    %w[de en].each do |locale|
      I18n.with_locale(locale) do
        assert I18n.t("quick_create.fields.preset_bot", default: nil).present?, "#{locale}: Label fehlt"
        vorlage = I18n.t("quick_create.fields.preset_bot_title", thema: "T", agent: "A", default: nil)
        assert vorlage.present?, "#{locale}: Hinweistext fehlt"
        assert_includes vorlage, "T"
        assert_includes vorlage, "A"
      end
    end
  end
end
