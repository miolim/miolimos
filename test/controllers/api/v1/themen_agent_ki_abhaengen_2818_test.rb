require "test_helper"

# #2818 (cca_builder): voreingestellten Agenten eines Themas per API setzen und
# ein Thema per API von einer KI abhängen — mit derselben Rechteprüfung wie im
# Web; das Frontmatter der KI zieht mit.
class Api::V1::ThemenAgentKiAbhaengen2818Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    CapabilityDefaults.grant_full!(@mensch)
    @agent = AgentActor.create!(name: "ta-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "Topic", %w[read create update])
    grant(@agent, "KnowledgeItem", %w[read create update])
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
    @helfer = AgentActor.create!(name: "helfer-#{SecureRandom.hex(3)}", description: "t")
    @eigenes = Topic.create!(name: "XJustiz", slug: "xj-#{SecureRandom.hex(3)}", creator: @mensch)
    @ober    = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    @fremdes = Topic.create!(name: "Fremd", slug: "fremd-#{SecureRandom.hex(3)}", creator: @mensch)
    @nur_lesen = Topic.create!(name: "Lesen", slug: "lesen-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @eigenes, actor: @agent, role: :owner)
    TopicMembership.create!(topic: @ober, actor: @agent, role: :editor)
    TopicMembership.create!(topic: @nur_lesen, actor: @agent, role: :viewer)
  end

  def json = JSON.parse(response.body)

  test "default_agent_id setzen, lesen, abräumen; falscher Wert 422; ohne Recht 403/404" do
    patch "/api/v1/topics/#{@eigenes.id}", params: { default_agent_id: @helfer.id }, headers: @headers, as: :json
    assert_response :success
    assert_equal [@helfer.id, @helfer.name], json["data"].values_at("default_agent_id", "default_agent_name")

    get "/api/v1/topics/#{@eigenes.id}", headers: @headers
    assert_equal @helfer.id, json["data"]["default_agent_id"]

    patch "/api/v1/topics/#{@eigenes.id}", params: { default_agent_id: @mensch.id }, headers: @headers, as: :json
    assert_response :unprocessable_entity
    assert_equal @helfer.id, @eigenes.reload.default_agent_id

    patch "/api/v1/topics/#{@eigenes.id}", params: { default_agent_id: "" }, headers: @headers, as: :json
    assert_response :success
    assert_nil @eigenes.reload.default_agent_id

    # Andere Felder lassen den Agenten stehen.
    @eigenes.update!(default_agent: @helfer)
    patch "/api/v1/topics/#{@eigenes.id}", params: { description: "neu" }, headers: @headers, as: :json
    assert_equal @helfer.id, @eigenes.reload.default_agent_id

    post "/api/v1/topics", params: { name: "Neu", slug: "neu-#{SecureRandom.hex(3)}", default_agent_id: @helfer.id },
                           headers: @headers, as: :json
    assert_response :created
    assert_equal @helfer.id, json["data"]["default_agent_id"]

    # Bearbeiter (nicht Verantwortlicher) und Betrachter: 403.
    patch "/api/v1/topics/#{@ober.id}", params: { default_agent_id: @helfer.id }, headers: @headers, as: :json
    assert_response :forbidden
    patch "/api/v1/topics/#{@nur_lesen.id}", params: { default_agent_id: @helfer.id }, headers: @headers, as: :json
    assert_response :forbidden
    patch "/api/v1/topics/#{@fremdes.id}", params: { default_agent_id: @helfer.id }, headers: @headers, as: :json
    assert_response :not_found
    assert_nil @nur_lesen.reload.default_agent_id
    assert_nil @fremdes.reload.default_agent_id
  end

  test "Thema von KI abhängen: Frontmatter stimmt, Rest bleibt; ohne Recht 404" do
    with_isolated_miolimos_base do
      ki = FileProxy.create(actor: @mensch, title: "XJustiz", item_type: :note, content: "Text",
                            topics: [@eigenes.slug, @ober.slug, @fremdes.slug])

      delete "/api/v1/knowledge_items/#{ki.uuid}/topics/#{@ober.slug}", headers: @headers
      assert_response :success
      assert_equal [@eigenes.slug, @fremdes.slug].sort, json["data"]["topics"].sort

      get "/api/v1/knowledge_items/#{ki.uuid}/content", headers: @headers
      fm = json["data"]["content"][/\A---\n.*?\n---\n/m]
      assert_includes fm, @eigenes.slug
      assert_not_includes fm, @ober.slug
      datei = File.read(FileProxy::BASE_PATH.join(ki.reload.file_path))
      assert_not_includes datei, @ober.slug
      assert_includes datei, "Text"

      # Fremdes (unsichtbares) Thema: 404, bleibt hängen.
      delete "/api/v1/knowledge_items/#{ki.uuid}/topics/#{@fremdes.id}", headers: @headers
      assert_response :not_found
      assert_includes ki.reload.topics, @fremdes

      # Nicht verknüpftes Thema: 404.
      delete "/api/v1/knowledge_items/#{ki.uuid}/topics/#{@ober.slug}", headers: @headers
      assert_response :not_found
    end
  end

  test "Thema abhängen braucht Schreibrecht an der KI" do
    with_isolated_miolimos_base do
      ki = FileProxy.create(actor: @mensch, title: "Nur lesen", item_type: :note, content: "",
                            topics: [@nur_lesen.slug])
      delete "/api/v1/knowledge_items/#{ki.uuid}/topics/#{@nur_lesen.slug}", headers: @headers
      assert_response :forbidden
      assert_includes ki.reload.topics, @nur_lesen
    end
  end
end
