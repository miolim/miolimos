require "test_helper"

# #2755 (cca_builder): (1) Beziehungen einer Person/Organisation über die
# API setzen; (2) vorhandene Personen/Organisationen finden, auch außerhalb
# der eigenen Themen (Personen/Organisationen sind gemeinsame Stammdaten).
class Api::V1::PersonenBeziehungen2755Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    @agent = AgentActor.create!(name: "cca-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "KnowledgeItem", %w[read create update])
    @thema = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    @fremd = Topic.create!(name: "Fremd", slug: "fremd-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @thema, actor: @agent, role: :editor)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  def ki(title, item_type, thema: nil)
    item = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: title, item_type: item_type,
                                 file_path: "knowledge/#{SecureRandom.hex(4)}.md", content_hash: SecureRandom.hex(32),
                                 file_created_at: Time.current, file_updated_at: Time.current, indexed_at: Time.current)
    KnowledgeItemTopic.create!(knowledge_item: item, topic: thema) if thema
    item
  end

  def anlegen(title, item_type, **mehr)
    post "/api/v1/knowledge_items", params: { title: title, item_type: item_type, content: "",
                                               topics: [@thema.slug], **mehr },
                                    headers: @headers, as: :json
    assert_response :created, response.body
    JSON.parse(response.body)["data"]
  end

  def finden(title, item_type = "person", **mehr)
    post "/api/v1/knowledge_items/find_or_create",
         params: { title: title, item_type: item_type, topic: @thema.slug, **mehr }, headers: @headers, as: :json
    JSON.parse(response.body)
  end

  # ── 1. Beziehungen ──────────────────────────────────────────────────────

  test "affiliations, parent_org und relationships per API setzen und lesen" do
    with_isolated_miolimos_base do
      uni = anlegen("Universität X", "organization")
      fak = anlegen("Fakultät Y", "organization", parent_org: uni["uuid"])
      assert_equal uni["uuid"], fak["parent_org"]
      assert_equal uni["uuid"], KnowledgeItem.find(fak["uuid"]).parent_org_uuid

      p1 = anlegen("Erika Muster", "person")
      p2 = anlegen("Max Muster", "person")
      patch "/api/v1/knowledge_items/#{p1['uuid']}",
            params: { affiliations: [{ org: fak["uuid"], role: "Professorin", from: "2020", primary: true }],
                      relationships: [{ to: p2["uuid"], kind: "Koautorin", from: "2021", until: "2024" }] },
            headers: @headers, as: :json
      assert_response :success, response.body
      data = JSON.parse(response.body)["data"]
      assert_equal [["Fakultät Y", "Professorin", true]], data["affiliations"].map { |a| a.values_at("org_title", "role", "primary") }
      assert_equal "2020-01-01", data["affiliations"].first["from"]
      assert_equal [["Max Muster", "Koautorin", "2024-01-01"]], data["relationships"].map { |r| r.values_at("to_title", "kind", "until") }

      # In der Datenbank — dort liest die Weboberfläche, an Person und Organisation.
      assert_equal ["Professorin"], KnowledgeItem.find(p1["uuid"]).affiliations_as_person.pluck(:role)
      get "/api/v1/knowledge_items/#{fak['uuid']}", headers: @headers
      assert_equal ["Erika Muster"], JSON.parse(response.body)["data"]["members"].map { |m| m["person_title"] }
    end
  end

  test "ein Update ohne die Felder lässt die Beziehungen stehen, [] löscht sie (#1075)" do
    with_isolated_miolimos_base do
      org = anlegen("Gericht Z", "organization")
      person = anlegen("Hanna Probe", "person", affiliations: [{ org: org["uuid"], role: "Richterin" }])
      assert_equal 1, KnowledgeItem.find(person["uuid"]).affiliations_as_person.count

      patch "/api/v1/knowledge_items/#{person['uuid']}", params: { content: "neu" }, headers: @headers, as: :json
      assert_response :success
      assert_equal 1, KnowledgeItem.find(person["uuid"]).affiliations_as_person.count

      patch "/api/v1/knowledge_items/#{person['uuid']}", params: { affiliations: [] }, headers: @headers, as: :json
      assert_response :success
      assert_equal 0, KnowledgeItem.find(person["uuid"]).affiliations_as_person.count
    end
  end

  test "kaputte Form gibt 422 statt eines halben Eintrags" do
    with_isolated_miolimos_base do
      person = anlegen("Form Probe", "person")
      patch "/api/v1/knowledge_items/#{person['uuid']}", params: { affiliations: "Gericht" }, headers: @headers, as: :json
      assert_response :unprocessable_entity
    end
  end

  # ── 2. Finden oder anlegen ──────────────────────────────────────────────

  test "ein themenloser Stub wird gefunden und ins eigene Thema übernommen" do
    with_isolated_miolimos_base do
      stub = ki("Anne Sanders", :person)
      # Seit #2872 ist der Stub lesbar (Stammdaten-Sicht); übernommen ins
      # Thema und damit beschreibbar wird er erst durch find_or_create.
      assert_empty stub.topics, "Ausgangslage: themenlos"

      antwort = finden("anne sanders")
      assert_response :ok
      assert_equal ["taken_over", stub.uuid], [antwort["result"], antwort.dig("data", "uuid")]
      assert_includes stub.reload.topics, @thema
      patch "/api/v1/knowledge_items/#{stub.uuid}", params: { content: "Professorin in Bayreuth." }, headers: @headers, as: :json
      assert_response :success, "danach beschreibbar"
    end
  end

  test "auch über einen Alias, und ein zweiter Aufruf findet dieselbe KI" do
    with_isolated_miolimos_base do
      stub = ki("Deutscher Richterbund", :organization)
      stub.update!(aliases: ["DRB"])
      assert_equal "taken_over", finden("DRB", "organization")["result"]
      antwort = finden("Deutscher Richterbund", "organization")
      assert_equal ["found", stub.uuid], [antwort["result"], antwort.dig("data", "uuid")]
      assert_equal 1, KnowledgeItem.where(title: "Deutscher Richterbund").count
    end
  end

  test "nichts gefunden: neu angelegt, im Thema, mit Alias" do
    with_isolated_miolimos_base do
      antwort = finden("Neue Person", "person", aliases: ["N. Person"])
      assert_response :created
      assert_equal "created", antwort["result"]
      item = KnowledgeItem.find(antwort.dig("data", "uuid"))
      assert_equal [@thema], item.topics.to_a
      assert_equal ["N. Person"], item.aliases
    end
  end

  # Hans (#2755): „Ich würde hier in miolimOS keine Grenze ziehen; auch andere
  # Personen sollen Kontaktdaten bekommen." Personen/Organisationen sind
  # gemeinsame Stammdaten — auch mit Kontaktdaten und aus fremden Themen.
  test "auch Kontakte mit Kontaktdaten und Einträge fremder Themen werden übernommen" do
    with_isolated_miolimos_base do
      kontakt = ki("Privat Person", :person)
      kontakt.contact_points.create!(kind: "phone", value: "0123")
      fremd = ki("Fremd Person", :person, thema: @fremd)

      antwort = finden("Privat Person")
      assert_equal ["taken_over", "0123"], [antwort["result"], antwort.dig("data", "contact_points", 0, "value")]

      antwort = finden("Fremd Person")
      assert_equal ["taken_over", fremd.uuid], [antwort["result"], antwort.dig("data", "uuid")]
      assert_equal [@thema, @fremd].map(&:slug).sort, fremd.reload.topics.map(&:slug).sort,
                   "das fremde Thema bleibt, das eigene kommt dazu"
    end
  end

  test "nur lesbar sichtbar: gefunden, aber kein Thema dazu" do
    with_isolated_miolimos_base do
      lese = Topic.create!(name: "Lese", slug: "lese-#{SecureRandom.hex(3)}", creator: @mensch)
      TopicMembership.create!(topic: lese, actor: @agent, role: :viewer)
      item = ki("Lese Person", :person, thema: lese)
      antwort = finden("Lese Person")
      assert_equal ["found", item.uuid], [antwort["result"], antwort.dig("data", "uuid")]
      assert_equal [lese], item.reload.topics.to_a
    end
  end

  test "zwei Treffer: Rückfrage statt Raten; falsches Thema oder falsche Art: 422" do
    with_isolated_miolimos_base do
      ki("Doppelt", :person)
      ki("Doppelt", :person)
      assert_equal "ambiguous", finden("Doppelt")["code"]
      assert_response :conflict

      finden("X", "note")
      assert_response :unprocessable_entity
      post "/api/v1/knowledge_items/find_or_create",
           params: { title: "X", item_type: "person", topic: @fremd.slug }, headers: @headers, as: :json
      assert_response :unprocessable_entity, "fremdes Thema ist nicht beschreibbar"
    end
  end
end
