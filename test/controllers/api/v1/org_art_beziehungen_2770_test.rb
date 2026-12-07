require "test_helper"

# #2770 (Hans/cca_builder): Organisationen bekommen eine Art (Gremium, Verbund …)
# neben der Rechtsform, und Beziehungen ZWISCHEN ZWEI ORGANISATIONEN kommen aus
# einem festen Katalog (RelationType mit fuer_organisationen) mit
# Gegenrichtung. Ist eine Person beteiligt, bleibt die Bezeichnung Freitext.
class Api::V1::OrgArtBeziehungen2770Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    @agent = AgentActor.create!(name: "ob-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "KnowledgeItem", %w[read create update])
    @thema = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @thema, actor: @agent, role: :editor)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  def katalog!
    RelationType.create!(name: "Mitglied von", inverse_name: "hat Mitglied", fuer_organisationen: true)
    RelationType.create!(name: "Kooperationspartner von", inverse_name: "Kooperationspartner von", fuer_organisationen: true)
    # Ein Wikilink-Typ ohne Markierung gehört NICHT zum Org-Katalog.
    RelationType.create!(name: "löst aus", inverse_name: "wird ausgelöst von")
  end

  def anlegen(title, item_type: "organization", **mehr)
    post "/api/v1/knowledge_items", params: { title: title, item_type: item_type, content: "", topics: [@thema.slug], **mehr },
                                    headers: @headers, as: :json
    JSON.parse(response.body)
  end

  def aendern(uuid, **felder)
    patch "/api/v1/knowledge_items/#{uuid}", params: felder, headers: @headers, as: :json
    JSON.parse(response.body)
  end

  test "Art der Organisation: anlegen, lesen, filtern, falscher Wert 422; neue Rechtsformen" do
    with_isolated_miolimos_base do
      rat = anlegen("E-Justice-Rat", org_kind: "gremium", legal_form: "nicht_rechtsfaehig")["data"]
      assert_response :created
      assert_equal ["gremium", "nicht_rechtsfaehig"], rat.values_at("org_kind", "legal_form")
      anlegen("Universität Muster", org_kind: "hochschule", legal_form: "koerperschaft_oer")
      # #2813: drei weitere Arten.
      %w[projekt internationale_organisation aus_und_fortbildung].each do |art|
        assert_equal art, anlegen("Org #{art}", org_kind: art)["data"]["org_kind"]
      end
      assert_equal "sonstige", OrgKinds::OPTIONS.last

      get "/api/v1/knowledge_items", params: { item_type: "organization", org_kind: "gremium" }, headers: @headers
      assert_equal ["E-Justice-Rat"], JSON.parse(response.body)["data"].map { |k| k["title"] }

      antwort = aendern(rat["uuid"], org_kind: "Gremium")
      assert_response :unprocessable_entity
      assert_includes antwort["error"], "behoerde, gericht, gremium"
      assert_equal "gremium", KnowledgeItem.find(rat["uuid"]).org_kind

      aendern(rat["uuid"], org_kind: "")
      assert_nil KnowledgeItem.find(rat["uuid"]).org_kind
    end
  end

  test "zwischen zwei Organisationen: nur Katalog, Schreibweise wird angeglichen, Gegenrichtung lesbar" do
    with_isolated_miolimos_base do
      katalog!
      rat = anlegen("E-Justice-Rat")["data"]
      land = anlegen("Ministerium Muster")["data"]

      antwort = aendern(land["uuid"], relationships: [{ to_uuid: rat["uuid"], kind: "Mitglied" }])
      assert_response :unprocessable_entity
      assert_equal "unknown_kind", antwort["code"]
      assert_equal ["Kooperationspartner von", "Mitglied von"], antwort["valid_kinds"]
      assert_empty KnowledgeItem.find(land["uuid"]).outgoing_relationships

      antwort = aendern(rat["uuid"], relationships: [{ to_uuid: land["uuid"], kind: "hat Mitglied" }])
      assert_response :unprocessable_entity
      assert_equal "Mitglied von", antwort["reverse_of"]

      data = aendern(land["uuid"], relationships: [{ to_uuid: rat["uuid"], kind: "mitglied von", from: "2016-07-01" }])["data"]
      assert_response :success
      assert_equal ["Mitglied von"], data["relationships"].map { |r| r["kind"] }

      get "/api/v1/knowledge_items/#{rat['uuid']}", headers: @headers
      eingehend = JSON.parse(response.body)["data"]["incoming_relationships"]
      assert_equal [["Ministerium Muster", "Mitglied von", "hat Mitglied"]],
                   eingehend.map { |r| r.values_at("from_title", "kind", "inverse_kind") }
    end
  end

  test "mit einer Person bleibt die Bezeichnung frei; ohne Katalog gilt überall Freitext" do
    with_isolated_miolimos_base do
      stiftung = anlegen("Stiftung Muster")["data"]
      person = anlegen("Erika Muster", item_type: "person")["data"]
      projekt = anlegen("Projekt Muster")["data"]

      # Ohne markierte Typen (andere Instanzen, Bestand): Freitext wie bisher.
      aendern(stiftung["uuid"], relationships: [{ to_uuid: projekt["uuid"], kind: "unterstützt" }])
      assert_response :success

      katalog!
      aendern(stiftung["uuid"], relationships: [{ to_uuid: person["uuid"], kind: "Herausgeberin eines Buchs von" }])
      assert_response :success
      aendern(person["uuid"], relationships: [{ to_uuid: projekt["uuid"], kind: "Projektleitung von" }])
      assert_response :success

      # Neu anlegen mit unbekannter Org↔Org-Beziehung: 422, und es entsteht nichts.
      assert_no_difference -> { KnowledgeItem.count } do
        anlegen("Verbund Muster", relationships: [{ to_uuid: projekt["uuid"], kind: "unterstützt" }])
      end
      assert_response :unprocessable_entity
    end
  end
end

# Web: Editor meldet die unbekannte Bezeichnung, die Gegenseite zeigt die Gegenrichtung.
class OrgBeziehungenWeb2770Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(password: "secretsecret")
    CapabilityDefaults.grant_full!(@hans)
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    RelationType.create!(name: "Mitglied von", inverse_name: "hat Mitglied", fuer_organisationen: true)
  end

  def stream = { "Accept" => "text/vnd.turbo-stream.html" }

  test "unbekannte Bezeichnung: 422 mit Meldung; gültige erscheint gegenüber als „hat Mitglied“" do
    with_isolated_miolimos_base do
      rat  = FileProxy.create(actor: @hans, title: "E-Justice-Rat", item_type: :organization, content: "")
      land = FileProxy.create(actor: @hans, title: "Ministerium Muster", item_type: :organization, content: "")

      patch knowledge_item_path(land.uuid), headers: stream,
            params: { relationships: [{ to: rat.title, to_uuid: rat.uuid, kind: "Mitglied" }] }
      assert_response :unprocessable_entity
      assert_includes response.body, "toast_stack"
      assert_includes response.body, "Mitglied von"
      assert_empty land.reload.outgoing_relationships

      patch knowledge_item_path(land.uuid), headers: stream,
            params: { relationships: [{ to: rat.title, to_uuid: rat.uuid, kind: "Mitglied von" }] }
      assert_response :success

      get knowledge_item_path(rat.uuid)
      assert_response :success
      assert_includes response.body, "↩ hat Mitglied"
      assert_not_includes response.body, "Mitglied von von"
    end
  end
end
