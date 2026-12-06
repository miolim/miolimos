require "test_helper"

# #2765 (cca_builder): Bild-KI über die API anlegen (multipart `file`),
# einbettbar per ![[Titel]] — wie das Einfügen im Editor.
class Api::V1::BildKi2765Test < ActionDispatch::IntegrationTest
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")

  setup do
    @mensch = create_human
    @agent = AgentActor.create!(name: "bild-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "KnowledgeItem", %w[read create update])
    @thema = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @thema, actor: @agent, role: :editor)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  def datei(bytes = PNG, typ = "image/png", name = "karte.png")
    f = Tempfile.new(["upload", File.extname(name)]).tap { |t| t.binmode; t.write(bytes); t.rewind }
    Rack::Test::UploadedFile.new(f.path, typ, true, original_filename: name)
  end

  def hochladen(**params)
    post "/api/v1/knowledge_items", params: params, headers: @headers
    JSON.parse(response.body)
  end

  test "PNG wird Bild-KI im Thema, Datei liegt unverändert ab, danach für den Agenten sichtbar" do
    with_isolated_miolimos_base do
      antwort = hochladen(file: datei, title: "Karte: Verbünde", topics: [@thema.slug])
      assert_response :created, response.body
      data = antwort["data"]
      assert_equal ["Karte: Verbünde", "image"], data.values_at("title", "item_type")
      assert data["file_path"].end_with?(".png")
      ki = KnowledgeItem.find(data["uuid"])
      assert_equal [@thema], ki.topics.to_a
      assert_equal PNG, File.binread(FileProxy::BASE_PATH.join(ki.file_path))

      get "/api/v1/knowledge_items/#{ki.uuid}", headers: @headers
      assert_response :success
    end
  end

  test "Nicht-Bild 415, falscher item_type und fehlender Titel 422, vergebener Titel 409" do
    with_isolated_miolimos_base do
      hochladen(file: datei("%PDF-1.4", "application/pdf", "x.pdf"), title: "X", topics: [@thema.slug])
      assert_response :unsupported_media_type

      hochladen(file: datei, title: "X", item_type: "note", topics: [@thema.slug])
      assert_response :unprocessable_entity

      hochladen(file: datei, title: " ", topics: [@thema.slug])
      assert_response :unprocessable_entity

      hochladen(file: datei, title: "Doppelt", topics: [@thema.slug])
      assert_response :created
      antwort = hochladen(file: datei, title: "doppelt", topics: [@thema.slug])
      assert_response :conflict
      assert_equal "title_taken", antwort["code"]
      assert_equal 1, KnowledgeItem.where("lower(title) = 'doppelt'").count
    end
  end

  test "ohne file bleibt das Text-Anlegen unverändert" do
    with_isolated_miolimos_base do
      post "/api/v1/knowledge_items", params: { title: "Text", item_type: "note", content: "x", topics: [@thema.slug] },
                                      headers: @headers, as: :json
      assert_response :created
      assert_equal "note", JSON.parse(response.body).dig("data", "item_type")
    end
  end
end
