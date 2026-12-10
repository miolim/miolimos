require "test_helper"

# #1737 (aus immoOS #1734) (Hans): „Die Texte, die Du geschrieben hast, würden zunächst im
# Entwurfsmodus stehen und dann erst durch meine Freigabe für die anderen
# Nutzer sichtbar werden."
class HilfeEntwurf1734Test < ActionDispatch::IntegrationTest
  setup do
    @admin = HumanActor.create!(name: "Hans", email: "he-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
    @mitarbeit = HumanActor.create!(name: "Mitarbeit", email: "he2-#{SecureRandom.hex(3)}@t.local",
                                    password: "secretsecret", role: :member)
    [@admin, @mitarbeit].each { |a| grant(a, "KnowledgeItem", %w[read create update]) }
    @karte = HelpCard.create!(key: "task", program_body: "Veröffentlicht", entwurf_body: "Entwurfstext",
                              entwurf_at: Time.current)
  end

  def anmelden(actor) = post("/login", params: { email: actor.email, password: "secretsecret" })

  test "Administratoren sehen den Entwurf mit Freigabe und Änderungen" do
    anmelden(@admin)
    get help_card_path(key: "task")
    assert_includes @response.body, "data-hilfe-entwurf"
    assert_includes @response.body, "Entwurfstext"
    assert_includes @response.body, I18n.t("hilfe.entwurf.veroeffentlichen")
    assert_includes @response.body, %(data-diff="neu")
  end

  test "alle anderen sehen nur die veröffentlichte Fassung" do
    anmelden(@mitarbeit)
    get help_card_path(key: "task")
    assert_includes @response.body, "Veröffentlicht"
    assert_not_includes @response.body, "Entwurfstext"
    assert_not_includes @response.body, "data-hilfe-entwurf"
  end

  test "ein Entwurf ohne veröffentlichte Fassung: die anderen sehen keine Hilfe" do
    @karte.update!(program_body: nil)
    anmelden(@mitarbeit)
    get help_card_path(key: "task")
    # Der Entwurf bleibt unsichtbar, statt einer Erklärung steht der Leer-Text
    # da — und seit #2847 (aus immoOS #1722) der Hinweis „keine Hilfe".
    assert_not_includes @response.body, "Entwurfstext"
    assert_includes @response.body, I18n.t("hilfe.noch_leer")
    assert_includes @response.body, I18n.t("hilfe.keine_hilfe")
  end

  test "Veröffentlichen und Verwerfen — nur Administratoren" do
    anmelden(@mitarbeit)
    post help_veroeffentlichen_path(key: "task")
    assert_response :forbidden
    assert_equal "Veröffentlicht", @karte.reload.program_body

    anmelden(@admin)
    post help_veroeffentlichen_path(key: "task")
    assert_response :success
    assert_equal "Entwurfstext", @karte.reload.program_body
    assert_not @karte.entwurf?
  end

  test "Verwerfen lässt die veröffentlichte Fassung stehen" do
    anmelden(@admin)
    delete help_entwurf_path(key: "task")
    assert_response :success
    assert_equal "Veröffentlicht", @karte.reload.program_body
    assert_not @karte.entwurf?
  end

  test "a): Speichern veröffentlicht, „Als Entwurf speichern“ hält zurück" do
    anmelden(@admin)
    patch help_path(key: "task"), params: { bereich: "program", text: "Zurückgehalten", als_entwurf: "1" }
    @karte.reload
    assert_equal "Veröffentlicht", @karte.program_body
    assert_equal "Zurückgehalten", @karte.entwurf_body
    assert_equal @admin, @karte.entwurf_actor

    patch help_path(key: "task"), params: { bereich: "program", text: "Gleich raus" }
    @karte.reload
    assert_equal "Gleich raus", @karte.program_body
    assert_not @karte.entwurf?
  end

  # #1737: Die Hinweisliste des Forks (Hinweise::HilfeEntwuerfe) gibt es
  # upstream nicht — hier sagt der Punkt am Fragezeichen im Card-Rücken, dass
  # ein Entwurf wartet; das prüft der Test darüber.
end
