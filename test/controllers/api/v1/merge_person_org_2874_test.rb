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

  # #2876 (cca_builder): Vor-/Nachname des Namens-Stubs landeten in der
  # Organisation („Bundesamt für" / „Justiz"). Nur Felder der Ziel-Art.
  test "Person → Organisation übernimmt keine Personenfelder; Person → Person schon" do
    with_isolated_miolimos_base do
      org  = anlegen("Bundesamt für Justiz", :organization, themen: [@thema.slug])
      stub = anlegen("Bundesamt für Justiz", :person)
      stub.update_columns(first_name: "Bundesamt für", last_name: "Justiz", gender: "male", orcid: "0000-0002-1825-0097")
      zusammenfuehren(stub, org)
      assert_response :success, response.body
      org.reload
      assert_equal [nil, nil, nil, nil], [org.first_name, org.last_name, org.gender, org.orcid]

      person = anlegen("Erika Muster", :person, themen: [@thema.slug])
      dup    = anlegen("E. Muster", :person)
      dup.update_columns(first_name: "Erika", last_name: "Muster")
      zusammenfuehren(dup, person)
      assert_response :success, response.body
      assert_equal %w[Erika Muster], person.reload.values_at(:first_name, :last_name)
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
