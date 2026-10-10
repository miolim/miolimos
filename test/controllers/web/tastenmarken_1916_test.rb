require "test_helper"

# #1916 (Hans): Cards per Taste fokussieren. Die Marken selbst setzt der
# Browser (die Position einer Card steht erst dort fest) — hier wird der WEG
# geprüft, auf dem die Einstellung dorthin kommt.
#
# Das ist die Lehre aus #1851: Dort war die Vorliebe im Modell und in der
# Ansicht geprüft, aber nicht der Controller dazwischen — und der warf den
# Wert still weg, weil er nicht in der Permit-Liste stand.
class Tastenmarken1916Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-1916-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task KnowledgeItem Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  test "die Marken sind von Anfang an an" do
    assert @hans.pref_stack_tastenmarken, "ohne Zutun angeschaltet — sonst entdeckt sie niemand"
  end

  test "die Einstellung erreicht den Stapel" do
    get "/dashboard"
    assert_response :success
    assert_match(/data-blade-stack-tastenmarken-value="true"/, @response.body)
  end

  # Der ganze Weg: Formular → Controller → Modell → zurück in die Oberfläche.
  test "das Haekchen laesst sich abwaehlen und kommt wirklich an" do
    patch "/settings/preferences", params: { preferences: { stack_tastenmarken: "0" } }
    assert_response :redirect
    assert_not @hans.reload.pref_stack_tastenmarken

    get "/dashboard"
    assert_match(/data-blade-stack-tastenmarken-value="false"/, @response.body)
  end

  test "und wieder anwaehlen" do
    @hans.update_preferences("stack_tastenmarken" => false)
    patch "/settings/preferences", params: { preferences: { stack_tastenmarken: "1" } }
    assert_response :redirect
    assert @hans.reload.pref_stack_tastenmarken
  end

  test "das Formular zeigt den Zustand" do
    get "/settings/blade/preferences"
    assert_response :success
    kaesten = @response.body[/<input type="checkbox" name="preferences\[stack_tastenmarken\]"[^>]*>/]
    assert kaesten, "Häkchen nicht gefunden"
    assert_includes kaesten, "checked"

    @hans.update_preferences("stack_tastenmarken" => false)
    get "/settings/blade/preferences"
    kaesten = @response.body[/<input type="checkbox" name="preferences\[stack_tastenmarken\]"[^>]*>/]
    assert_not_includes kaesten, "checked"
  end

  # Hans: „Sollte es auf jeder Karte geben." Der Kopier-Knopf trägt die Marke,
  # also darf er auf keinem Rücken fehlen — Listen-Karten hatten bisher keinen.
  test "auch Listen-Karten haben den Knopf, der die Marke traegt" do
    thema = create_topic(creator: @hans, name: "Markenthema")
    get "/topics/#{thema.slug}"
    assert_response :success
    assert_match(/class="[^"]*blade-copy[^"]*group\/marke/, @response.body,
                 "der Knopf mit der Marken-Hülle fehlt auf dem Listen-Rücken")
  end

  test "der Knopf tragt die Huelle fuer Marke und Symbol" do
    thema = create_topic(creator: @hans, name: "Huellenthema")
    get "/topics/#{thema.slug}"
    assert_match(/data-blade-copy-icon/, @response.body,
                 "das Kopier-Symbol braucht seine Marke, um beim Hover zu tauschen")
  end
end
