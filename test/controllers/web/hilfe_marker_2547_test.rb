require "test_helper"

# #2847 (aus immoOS #2547 übernommen): Die Markerliste für den Hilfe-Modus
# (Taste H) — die Hilfe zum offenen Reiter, sonst die der Karte; Entwürfe nur
# für Administratoren.
class HilfeMarker2547Test < ActionDispatch::IntegrationTest
  FELD = "knowledge.person_tabs.communication".freeze

  setup do
    @admin = HumanActor.create!(name: "Admin", email: "hm-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
    @mitarbeit = HumanActor.create!(name: "Mitarbeit", email: "hm2-#{SecureRandom.hex(3)}@t.local",
                                    password: "secretsecret", role: :member)
    [@admin, @mitarbeit].each { |a| grant(a, "KnowledgeItem", %w[read]) }
  end

  def anmelden(actor) = post("/login", params: { email: actor.email, password: "secretsecret" })

  def marker(key)
    get help_marker_path(key: key), headers: { "Accept" => "application/json" }
    assert_response :success
    JSON.parse(@response.body)
  end

  test "Hilfe zum Reiter; ohne sie die der Karte; ohne beide nichts" do
    HelpCard.create!(key: "ki.communication", program_body: "Der Reiter :feld:#{FELD}: und :ui:hilfe_xyz_gibts_nicht:.")
    HelpCard.create!(key: "ki", user_body: "Allgemein :bereich:tasks.list_search_placeholder:")
    anmelden(@mitarbeit)

    d = marker("ki.communication")
    assert_equal "ki.communication", d["key"]
    assert_includes d["marker"], { "art" => "feld", "schluessel" => FELD,
                                   "text" => I18nBeschriftungen.text(FELD) }

    d = marker("ki.invoices")
    assert_equal "ki", d["key"], "kein Text zum Reiter → die Hilfe der Karte"
    assert_equal ["tasks.list_search_placeholder"], d["marker"].map { |m| m["schluessel"] }

    assert_equal({ "key" => nil, "marker" => [] }, marker("task.details"))
  end

  test "Entwürfe nur für Administratoren" do
    HelpCard.create!(key: "task", entwurf_body: "Neu: :feld:#{FELD}:", entwurf_at: Time.current)
    anmelden(@mitarbeit)
    assert_nil marker("task")["key"]

    anmelden(@admin)
    assert_equal [FELD], marker("task")["marker"].map { |m| m["schluessel"] }
  end

  # #2847: Listen-Arten tragen einen Doppelpunkt. Kodiert (%3A, wie im Fork per
  # encodeURIComponent) trifft die Route nicht — der Hilfe-Modus schickt ihn
  # deshalb unkodiert (hilfe_modus_controller#_marker).
  test "Listen-Arten: der Doppelpunkt steht unkodiert im Pfad" do
    HelpCard.create!(key: "list:tasks", user_body: "Erst :feld:tasks.list_search_placeholder:.")
    anmelden(@mitarbeit)
    get "/help/list:tasks/marker", headers: { "Accept" => "application/json" }
    assert_response :success
    assert_equal "list:tasks", JSON.parse(@response.body)["key"]
    get "/help/list%3Atasks/marker", headers: { "Accept" => "application/json" }
    assert_response :not_found
  end

  test "ein Schlüssel außerhalb des Formats wird abgelehnt" do
    anmelden(@admin)
    get "/help/TASK/marker", headers: { "Accept" => "application/json" }
    assert_includes [400, 404], response.status
  end
end
