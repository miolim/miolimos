require "test_helper"

# #2773 (cca_builder): Personen-Stammdaten (Vorname, Nachname, Geschlecht,
# Titel …) über die API lesen und schreiben — vorher ging nur orcid durch.
class Api::V1::StammdatenApi2773Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    @agent = AgentActor.create!(name: "sd-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "KnowledgeItem", %w[read create update])
    @thema = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @thema, actor: @agent, role: :editor)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  def anlegen(title, **mehr)
    post "/api/v1/knowledge_items", params: { title: title, item_type: "person", content: "", topics: [@thema.slug], **mehr },
                                    headers: @headers, as: :json
    JSON.parse(response.body)["data"]
  end

  def aendern(uuid, **felder)
    patch "/api/v1/knowledge_items/#{uuid}", params: felder, headers: @headers, as: :json
    JSON.parse(response.body)
  end

  test "lesen, schreiben, nur gesendete Felder ändern sich, leer räumt ab" do
    with_isolated_miolimos_base do
      p = anlegen("Erika Muster", first_name: "Erika", gender: "female")
      assert_response :created
      assert_equal ["Erika", "female", nil], p.values_at("first_name", "gender", "academic_title")

      data = aendern(p["uuid"], last_name: "Muster", academic_title: "Prof. Dr.", salutation: "Frau")["data"]
      assert_response :success
      assert_equal ["Erika", "Muster", "female", "Prof. Dr.", "Frau"],
                   data.values_at("first_name", "last_name", "gender", "academic_title", "salutation")

      ki = KnowledgeItem.find(p["uuid"])
      assert_equal "Prof. Dr.", ki.academic_title
      assert_includes File.read(FileProxy::BASE_PATH.join(ki.file_path)), "academic_title: Prof. Dr."

      data = aendern(p["uuid"], salutation: "")["data"]
      assert_nil data["salutation"]
      assert_equal "Muster", data["last_name"]

      get "/api/v1/knowledge_items", params: { title: "Erika Muster" }, headers: @headers
      assert_equal "Prof. Dr.", JSON.parse(response.body)["data"].first["academic_title"]
    end
  end

  test "falscher Katalogwert: 422 mit erlaubten Werten, nichts geändert" do
    with_isolated_miolimos_base do
      p = anlegen("Max Muster", gender: "male")
      antwort = aendern(p["uuid"], gender: "männlich", last_name: "Muster")
      assert_response :unprocessable_entity
      assert_includes antwort["error"], "female, male, diverse"
      ki = KnowledgeItem.find(p["uuid"])
      assert_equal ["male", nil], [ki.gender, ki.last_name]

      post "/api/v1/knowledge_items", params: { title: "Org", item_type: "organization", content: "", legal_form: "behoerde",
                                                 topics: [@thema.slug] }, headers: @headers, as: :json
      assert_response :unprocessable_entity
      assert_nil KnowledgeItem.find_by(title: "Org"), "kein halber Eintrag"
    end
  end

  test "find_or_create: Stammdaten nur beim Anlegen, ein Treffer bleibt unberührt" do
    with_isolated_miolimos_base do
      post "/api/v1/knowledge_items/find_or_create",
           params: { title: "Neu Person", item_type: "person", topic: @thema.slug, first_name: "Neu", gender: "diverse" },
           headers: @headers, as: :json
      assert_response :created
      assert_equal ["Neu", "diverse"], JSON.parse(response.body)["data"].values_at("first_name", "gender")

      post "/api/v1/knowledge_items/find_or_create",
           params: { title: "Neu Person", item_type: "person", topic: @thema.slug, first_name: "Anders" },
           headers: @headers, as: :json
      assert_response :ok
      assert_equal "Neu", JSON.parse(response.body).dig("data", "first_name")
    end
  end

  test "Notizen bekommen keine Stammdaten-Felder in der Antwort" do
    with_isolated_miolimos_base do
      post "/api/v1/knowledge_items", params: { title: "Notiz", item_type: "note", content: "x", topics: [@thema.slug] },
                                      headers: @headers, as: :json
      refute JSON.parse(response.body)["data"].key?("first_name")
    end
  end
end
