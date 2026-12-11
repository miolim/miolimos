require "test_helper"

# #2871 (cca_builder, Hans in #2868): Agenten bereiten Anschreiben als Entwurf
# vor. Final/Signatur/Versand bleiben Menschen vorbehalten; anlegen nur in
# Themen, in die der Agent schreiben darf; jedes nicht auflösbare Feld ist
# ein 422 mit Feldnamen statt eines still leeren Briefs.
class Api::V1::Documents2871Test < ActionDispatch::IntegrationTest
  setup do
    @mensch = create_human
    CapabilityDefaults.grant_full!(@mensch)
    @agent = AgentActor.create!(name: "doc-#{SecureRandom.hex(3)}", description: "t", visibility_restricted: true)
    CapabilityDefaults.grant_agent_default!(@agent)
    @headers = { "Authorization" => "Bearer #{api_token_for(@agent)}" }

    @eigenes    = Topic.create!(name: "IFG", slug: "ifg-#{SecureRandom.hex(3)}", creator: @mensch)
    @nur_lesen  = Topic.create!(name: "Lesen", slug: "lesen-#{SecureRandom.hex(3)}", creator: @mensch)
    TopicMembership.create!(topic: @eigenes, actor: @agent, role: :editor)
    TopicMembership.create!(topic: @nur_lesen, actor: @agent, role: :viewer)

    @org   = ki("Beispiel GmbH", :organization)
    FileProxy.update(actor: @mensch, knowledge_item: @org, issuer: true)
    @chefin = ki("Erika Muster", :person)
    Affiliation.create!(person: @chefin, organization: @org, role: "Geschäftsführerin", primary: true)
    @amt   = ki("Bundesamt für Beispiele", :organization)
    @body  = ki("Brief - Antrag nach IFG", :note)
    [@org, @chefin, @amt, @body].each { |k| k.topics << @eigenes }
  end

  def ki(titel, art) = FileProxy.create(actor: @mensch, title: titel, item_type: art, content: "")
  def json = JSON.parse(response.body)

  # Kein Chrome im Test: den PDF-Render ersetzen (Muster aus document_renderer_test).
  def stub_singleton(mod, name, impl)
    original = mod.method(name)
    mod.define_singleton_method(name, impl)
    yield
  ensure
    mod.singleton_class.send(:remove_method, name) rescue nil
    mod.define_singleton_method(name, original) if original
  end

  def anlegen(**extra)
    post "/api/v1/documents", headers: @headers, as: :json, params: {
      kind: "brief", subject: "Antrag nach § 1 IFG", recipient_uuid: @amt.uuid,
      issuer_uuid: @org.uuid, signer_uuid: @chefin.uuid, body_ki_uuid: @body.uuid,
      document_date: "2026-12-11", topic: @eigenes.slug
    }.merge(extra)
  end

  test "anlegen: Entwurf mit allen Feldern, Funktion des Unterzeichners aus der Affiliation" do
    anlegen(status: "final")
    assert_response :created
    d = json["data"]
    assert_equal "entwurf", d["status"], "Status ist über die API nicht setzbar"
    assert_equal [@amt.uuid, @org.uuid, @chefin.uuid, @body.uuid],
                 d.values_at("recipient_uuid", "issuer_uuid", "signer_uuid", "body_ki_uuid")
    assert_equal "Geschäftsführerin", d["signer_role"]
    assert_equal [@eigenes.slug, "2026-12-11", "Antrag nach § 1 IFG"], d.values_at("topic", "document_date", "subject")
    assert d["url"].end_with?("/documents?stack=list:documents,document:#{d['id']}"), d["url"]
    assert_equal @agent.id, Document.find(d["id"]).creator_id

    get "/api/v1/documents/#{d['id']}", headers: @headers
    assert_response :success
    assert_equal "Sehr geehrte Damen und Herren", json["data"]["salutation_line"]
  end

  test "Thema nur beschreibbar; unbekannte KI, falsches Datum, andere Art: 422 mit Feld" do
    { { topic: @nur_lesen.slug } => "topic",
      { topic: "gibt-es-nicht" } => "topic",
      { recipient_uuid: SecureRandom.uuid } => "recipient_uuid",
      { issuer_uuid: @amt.uuid } => "issuer_uuid",            # kein Aussteller
      { signer_uuid: @amt.uuid } => "signer_uuid",            # keine Person
      { document_date: "11.12.2026" } => "document_date",
      { kind: "nda" } => "kind" }.each do |extra, feld|
      assert_no_difference -> { Document.count } do
        anlegen(**extra)
      end
      assert_response :unprocessable_entity
      assert_equal feld, json["field"], extra.inspect
    end
  end

  test "unsichtbare KI ist für den Agenten wie nicht vorhanden" do
    fremd = ki("Geheime Person", :person)
    anlegen(recipient_uuid: fremd.uuid)
    assert_response :unprocessable_entity
    assert_equal "recipient_uuid", json["field"]
  end

  test "ändern: nur im Entwurf; final antwortet 403 locked; Aussteller-Wechsel zieht Unterzeichner nach" do
    anlegen
    id = json["data"]["id"]

    andere = ki("Andere AG", :organization)
    FileProxy.update(actor: @mensch, knowledge_item: andere, issuer: true)
    andere.topics << @eigenes
    patch "/api/v1/documents/#{id}", headers: @headers, as: :json,
          params: { issuer_uuid: andere.uuid, subject: "Neu", salutation: "Sehr geehrte Frau Muster," }
    assert_response :success
    assert_nil json["data"]["signer_uuid"], "Unterzeichner gehört nicht zur neuen Firma"
    assert_equal ["Neu", "Sehr geehrte Frau Muster,"], json["data"].values_at("subject", "salutation_line")

    patch "/api/v1/documents/#{id}", headers: @headers, as: :json, params: { recipient_uuid: "" }
    assert_nil json["data"]["recipient_uuid"]

    Document.find(id).update!(status: :final)
    patch "/api/v1/documents/#{id}", headers: @headers, as: :json, params: { subject: "zu spät" }
    assert_response :forbidden
    assert_equal "locked", json["code"]
    assert_equal "Neu", Document.find(id).subject
  end

  test "fremde und nicht-Brief-Dokumente sind unsichtbar" do
    fremd = Document.create!(kind: :brief, creator: @mensch)
    nda   = Document.create!(kind: :nda, creator: @mensch, topic: @eigenes)
    [fremd, nda].each do |d|
      get "/api/v1/documents/#{d.id}", headers: @headers
      assert_response :not_found
      patch "/api/v1/documents/#{d.id}", headers: @headers, as: :json, params: { subject: "x" }
      assert_response :not_found
    end
  end

  test "pdf: Vorschau des Druckbilds" do
    anlegen
    id = json["data"]["id"]
    html = nil
    stub_singleton(DocumentPdf, :render, ->(h) { html = h; "%PDF-1.4 vorschau" }) do
      get "/api/v1/documents/#{id}/pdf", headers: @headers
    end
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_includes html, "Antrag nach § 1 IFG"
    assert_includes html, "Bundesamt für Beispiele"
    assert_includes html, "Geschäftsführerin"
  end
end
