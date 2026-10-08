require "test_helper"

# #1850 (aus immoOS #1491): Die Regel „IBAN gehört an die Bankverbindung" gilt
# auch über die Operations-API — sonst wird sie an der Oberfläche durchgesetzt
# und über die Schnittstelle umgangen.
class IdentifierIban1850ApiTest < ActionDispatch::IntegrationTest
  setup do
    @agent = AgentActor.create!(name: "api-#{SecureRandom.hex(3)}", description: "Test")
    grant(@agent, "KnowledgeItem", %w[read create update])
    @headers = { "Authorization" => "Bearer #{ApiToken.issue!(actor: @agent, name: 'T').token}",
                 "Content-Type" => "application/json" }
    actor = HumanActor.create!(name: "Hans", email: "ia-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @kontakt = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Beispiel GmbH",
                                     item_type: :organization, creator: actor,
                                     file_path: "organizations/bsp-#{SecureRandom.hex(3)}.md",
                                     content_hash: SecureRandom.hex(8))
  end

  test "eine IBAN-Kennung wird mit sprechender Meldung abgewiesen" do
    patch "/api/v1/knowledge_items/#{@kontakt.uuid}",
          params: { identifiers: [ { label: "IBAN", value: "DE89370400440532013000" } ] }.to_json,
          headers: @headers
    assert_response :unprocessable_entity
    assert_match(/IBAN/, JSON.parse(@response.body)["error"])
    assert_empty @kontakt.reload.identifiers
  end

  test "andere Kennungen gehen weiterhin durch" do
    patch "/api/v1/knowledge_items/#{@kontakt.uuid}",
          params: { identifiers: [ { label: "USt-IdNr", value: "DE123456789" } ] }.to_json,
          headers: @headers
    assert_response :success
    assert_equal [ "USt-IdNr" ], @kontakt.reload.identifiers.map(&:label)
  end
end
