require "test_helper"

# #1851: Das Häkchen in den Vorlieben und der Weg bis zum Stapel. Ohne beides
# wäre die Einstellung da, käme aber nie an.
class CardFullWidthForm1851Test < ActionDispatch::IntegrationTest
  setup do
    @actor = HumanActor.create!(name: "Hans", email: "fwf-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
    %w[Task KnowledgeItem Topic Actor].each { |r| grant(@actor, r, %w[read create update delete]) }
    post "/login", params: { email: @actor.email, password: "secretsecret" }
  end

  test "das Formular zeigt neben jeder Breite ein Haekchen" do
    get "/settings/blade/preferences"
    assert_response :success
    assert_includes @response.body, 'name="preferences[card_full_width][]"'
    assert_includes @response.body, 'value="task"'
    assert_includes @response.body, I18n.t("preferences.card_full_width_short")
  end

  test "ein gesetztes Haekchen steht beim naechsten Aufruf da" do
    @actor.update_preferences("card_full_width" => [ "task" ])
    get "/settings/blade/preferences"
    kaestchen = @response.body[/<input type="checkbox" name="preferences\[card_full_width\]\[\]"\s+value="task"[^>]*>/m]
    assert kaestchen, "Kästchen für task nicht gefunden"
    assert_includes kaestchen, "checked"
  end

  # Der Stapel liest die Einstellung aus einem Data-Attribut — fehlt es, bliebe
  # die Vorliebe im Browser unsichtbar.
  test "die Einstellung erreicht den Stapel" do
    @actor.update_preferences("card_full_width" => [ "task", "list:topic" ])
    get "/dashboard"
    assert_response :success
    assert_includes @response.body, "data-blade-stack-card-full-width-value"
    assert_match(/data-blade-stack-card-full-width-value='\[&quot;task&quot;,&quot;list:topic&quot;\]'/, @response.body)
  end

  test "ohne Einstellung steht dort eine leere Liste" do
    get "/dashboard"
    assert_match(/data-blade-stack-card-full-width-value='\[\]'/, @response.body)
  end

  # #1851 R1: Der WEG über den Controller — das Modell allein zu prüfen reicht
  # nicht. Genau hier fehlte das Feld in der Permit-Liste: Häkchen wie Knopf
  # schickten brav ihre Werte, und der Controller warf sie still weg. Im
  # Browser sah es aus, als funktioniere es — bis zum nächsten Neuladen.
  test "das Formular speichert die gewaehlten Kartenarten wirklich" do
    patch "/settings/preferences",
          params: { preferences: { card_full_width: [ "task", "list:topic" ] } }
    assert_response :redirect
    assert_equal [ "task", "list:topic" ], @actor.reload.pref_card_full_width
  end

  test "das Abwaehlen der letzten Kartenart kommt auch durch" do
    @actor.update_preferences("card_full_width" => [ "task" ])
    # So sendet ein Formular eine geleerte Mehrfachauswahl.
    patch "/settings/preferences", params: { preferences: { card_full_width: [ "" ] } }
    assert_response :redirect
    assert_empty @actor.reload.pref_card_full_width
  end

  test "der Knopf in der Card speichert ueber denselben Weg" do
    patch "/settings/preferences",
          params: { preferences: { card_full_width: [ "task" ] } },
          headers: { "Accept" => "application/json" }
    assert_response :success
    assert @actor.reload.card_full_width?("task")
  end
end
