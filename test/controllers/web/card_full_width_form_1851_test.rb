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
end
