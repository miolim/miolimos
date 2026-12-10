require "test_helper"

# #2844 (aus immoOS #1981 R1 übernommen; Hans: „Bitte im Falle von angewandten
# Filtern das Icon orange und gefüllt anzeigen, damit auf den ersten Blick klar
# ist, dass ein Filter anliegt."). Alle Filter-Knöpfe gehen über
# ApplicationHelper#filter_symbol_klasse.
class FilterSymbolOrange1981Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(password: "secretsecret")
    %w[Task Invoice Document Actor Topic KnowledgeItem].each { |rt| grant(@hans, rt, %w[read]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  def knopf(schluessel)
    Nokogiri::HTML5(response.body).at_css("[data-ui-icon='#{schluessel}']")["class"].split
  end

  test "Aufgabenliste: Filter-Symbol grau ohne, orange und gefüllt mit Filter" do
    get list_card_tasks_path
    assert_response :success
    assert_includes knopf(:liste_filter_oeffnen), "text-slate-500"

    get list_card_tasks_path(priority: "high")
    assert_includes knopf(:liste_filter_oeffnen), "text-orange-500"
    assert_includes knopf(:liste_filter_oeffnen), "[&_svg]:fill-current"
  end

  test "Belege und Dokumente: dasselbe Signal" do
    get list_card_invoices_path
    assert_includes knopf(:liste_filtern), "text-slate-500"
    get list_card_invoices_path(direction: "incoming")
    assert_includes knopf(:liste_filtern), "text-orange-500"

    get list_card_documents_path
    assert_includes knopf(:liste_filtern), "text-slate-500"
    get list_card_documents_path(kind: "letter")
    assert_includes knopf(:liste_filtern), "text-orange-500"
  end
end
