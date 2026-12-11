require "test_helper"

# #2874 (cca_builder): merge_into Person → Organisation brach nach
# Teiländerungen mit 403 ab — die Übernahme ins Thema galt nur bei gleicher
# Art, das fehlende Schreibrecht fiel erst im Papierkorb-Schritt auf
# (Verweise umgehängt, Body angehängt, Quelle stehen geblieben).
class Api::V1::MergePersonOrg2874Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    CapabilityDefaults.grant_full!(@mensch)
    @agent = AgentActor.create!(name: "cca-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    grant(@agent, "KnowledgeItem", %w[read create update delete])
    @thema = Topic.create!(name: "CCA", slug: "cca-#{SecureRandom.hex(3)}", creator: @mensch)
    @fremd = Topic.create!(name: "Fremd", slug: "fremd-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @thema, actor: @agent, role: :editor)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }
  end

  def anlegen(titel, art, themen: [], text: "")
    FileProxy.create(actor: @mensch, title: titel, item_type: art, content: text, topics: themen)
  end

  def zusammenfuehren(quelle, ziel)
    post "/api/v1/knowledge_items/#{quelle.uuid}/merge_into", params: { target_uuid: ziel.uuid }, headers: @headers
  end

  test "themenloser Person-Stub geht in die Organisation auf" do
    with_isolated_miolimos_base do
      ziel   = anlegen("Bundesministerium der Justiz und für Verbraucherschutz", :organization, themen: [@thema.slug])
      quelle = anlegen("Bundesministerium der Justiz", :person, text: "Stub-Notiz")
      quelle.contact_points.create!(kind: :email, value: "poststelle@example.org")

      zusammenfuehren(quelle, ziel)
      assert_response :success, response.body
      assert quelle.reload.deleted_at.present?, "Quelle im Papierkorb"
      assert_equal ["poststelle@example.org"], ziel.reload.contact_points.pluck(:value)
      assert_includes ziel.body, "Stub-Notiz"
    end
  end

  test "ohne Schreibrecht am Ziel: 403, und nichts ist verändert" do
    with_isolated_miolimos_base do
      ziel   = anlegen("Bundesamt für Beispiele", :organization, themen: [@fremd.slug])
      quelle = anlegen("Bundesamt für Beispiele", :person, themen: [@thema.slug], text: "Stub-Notiz")
      quelle.contact_points.create!(kind: :email, value: "amt@example.org")
      body_vorher = ziel.reload.body

      zusammenfuehren(quelle, ziel)
      assert_response :forbidden
      assert_nil quelle.reload.deleted_at
      assert_equal ["amt@example.org"], quelle.contact_points.pluck(:value), "Kontaktdaten nicht umgezogen"
      assert_equal body_vorher, ziel.reload.body, "Body nicht angehängt"
      assert_equal [@fremd], ziel.topics.to_a
    end
  end
end
