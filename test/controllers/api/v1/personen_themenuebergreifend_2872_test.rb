require "test_helper"

# #2872 (cca_builder, Hans in #2868: „Du sollst die Möglichkeit [haben], über
# alle Personen/Organisationen zu suchen."): Wer in einem Thema schreibt,
# liest Personen/Organisationen themenübergreifend (Linie aus #2755); andere
# KI-Arten bleiben themengebunden. Dazu eine Dublettenliste nach der Regel
# von PersonOrgFinden.treffer, und merge_into über Themengrenzen.
class Api::V1::PersonenThemenuebergreifend2872Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    CapabilityDefaults.grant_full!(@mensch)
    @agent = AgentActor.create!(name: "cca-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "KnowledgeItem", %w[read create update])
    @thema = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    @fremd = Topic.create!(name: "Fremd", slug: "fremd-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @thema, actor: @agent, role: :editor)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  def ki(title, item_type, thema: nil, aliases: [], vor: 0)
    item = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: title, item_type: item_type, aliases: aliases,
                                 file_path: "knowledge/#{SecureRandom.hex(4)}.md", content_hash: SecureRandom.hex(32),
                                 file_created_at: Time.current, file_updated_at: Time.current, indexed_at: Time.current,
                                 created_at: vor.days.ago)
    KnowledgeItemTopic.create!(knowledge_item: item, topic: thema) if thema
    item
  end

  def json = JSON.parse(response.body)

  test "index/show: Personen und Organisationen aus fremden Themen sichtbar, Notizen nicht" do
    org   = ki("Bundesministerium der Beispiele", :organization, thema: @fremd)
    los   = ki("Erika Beispiel", :person)
    notiz = ki("Bundesministerium der Beispiele – Notiz", :note, thema: @fremd)

    get "/api/v1/knowledge_items", params: { q: "bundesministerium der beispiele" }, headers: @headers
    assert_response :success
    assert_equal [org.uuid], json["data"].map { |d| d["uuid"] }

    get "/api/v1/knowledge_items/#{los.uuid}", headers: @headers
    assert_response :success
    get "/api/v1/knowledge_items/#{notiz.uuid}", headers: @headers
    assert_response :not_found
  end

  test "ohne Schreibrecht in irgendeinem Thema bleibt die Sicht themengebunden" do
    TopicMembership.where(actor: @agent).update_all(role: TopicMembership.roles[:viewer])
    org = ki("Fremdes Amt", :organization, thema: @fremd)
    get "/api/v1/knowledge_items/#{org.uuid}", headers: @headers
    assert_response :not_found
  end

  test "on_behalf_of eines Menschen ohne Recht: strenge Sicht des Anfragenden" do
    org = ki("Fremdes Amt", :organization, thema: @fremd)
    mitglied = create_human(role: :member)
    get "/api/v1/knowledge_items/#{org.uuid}", params: { on_behalf_of: mitglied.id }, headers: @headers
    assert_response :not_found
  end

  test "duplicates: Titel und Alias ohne Groß-/Kleinschreibung, Ketten zusammengezogen, älteste zuerst" do
    alt  = ki("Bundesministerium der Justiz", :organization, vor: 30, aliases: ["BMJ"])
    neu  = ki("bundesministerium der justiz ", :organization, thema: @fremd, vor: 1)
    kurz = ki("BMJ", :organization, thema: @thema, vor: 5)
    ki("Bundesministerium der Justiz", :person)           # andere Art: kein Treffer
    ki("Einzelstück", :organization)
    weg = ki("BMJ", :organization)
    weg.update_columns(deleted_at: Time.current)          # im Papierkorb: kein Treffer

    get "/api/v1/knowledge_items/duplicates", params: { item_type: "organization" }, headers: @headers
    assert_response :success
    gruppe = json["data"].find { |g| g["items"].any? { |i| i["uuid"] == alt.uuid } }
    assert_equal [alt.uuid, kurz.uuid, neu.uuid], gruppe["items"].map { |i| i["uuid"] }
    assert_equal [@fremd.slug], gruppe["items"].last["topics"]

    get "/api/v1/knowledge_items/duplicates", params: { item_type: "note" }, headers: @headers
    assert_response :unprocessable_entity
  end

  # Zusammenführen legt die Dublette in den Papierkorb und braucht darum das
  # Löschrecht — Builder-Agenten haben es (capabilities:sync), cca_builder also.
  test "ohne Löschrecht wird die fremde Dublette auch nicht vorab übernommen" do
    ziel = ki("Bundesamt für Beispiele", :organization, thema: @thema)
    dup  = ki("Bundesamt für Beispiele", :organization, thema: @fremd)
    post "/api/v1/knowledge_items/#{dup.uuid}/merge_into", params: { target_uuid: ziel.uuid }, headers: @headers
    assert_response :forbidden
    assert_equal [@fremd], dup.reload.topics.to_a
  end

  test "merge_into führt eine Dublette aus einem fremden Thema zusammen" do
    grant(@agent, "KnowledgeItem", %w[read create update delete])
    with_isolated_miolimos_base do
      ziel = FileProxy.create(actor: @mensch, title: "Bundesamt für Beispiele", item_type: :organization,
                              content: "", topics: [@thema.slug])
      dup  = FileProxy.create(actor: @mensch, title: "Bundesamt für Beispiele (2)", item_type: :organization,
                              content: "", topics: [@fremd.slug])
      post "/api/v1/knowledge_items/#{dup.uuid}/merge_into", params: { target_uuid: ziel.uuid }, headers: @headers
      assert_response :success, response.body
      assert dup.reload.deleted_at.present?, "Dublette im Papierkorb"
      assert_equal [@fremd.slug, @thema.slug].sort, ziel.reload.topics.map(&:slug).sort, "Themen der Dublette kommen ans Ziel"
    end
  end
end
