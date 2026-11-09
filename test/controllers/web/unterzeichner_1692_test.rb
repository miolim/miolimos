require "test_helper"

# #1692 (Hans): „Briefe mit Organisation als Aussteller — dort wird auch die
# Organisation als Unterzeichner geführt. Besser sollte eine Person mit
# Rollenbezeichnung genannt werden."
#
# Zwei Wege, ein Feld: Auswahl aus den Affiliations der Aussteller-Organisation
# (Person UND Funktion in einem Klick) oder freie Personenwahl mit eigener
# Funktionsangabe. Hans: „nur Vorschlag mit Klick" — keine stille Vorbelegung.
# Die Funktion ist als Text eingefroren.
class Unterzeichner1692Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "sig-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    grant(@hans, "Task",          %w[read create update delete])
    grant(@hans, "KnowledgeItem", %w[read create update])
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @org  = FileProxy.create(actor: @hans, title: "miolim UG (haftungsbeschränkt)", item_type: :organization, content: "")
    FileProxy.update(actor: @hans, knowledge_item: @org, issuer: true)
    @hsg  = FileProxy.create(actor: @hans, title: "Hans Siem Groth", item_type: :person, content: "")
    @anna = FileProxy.create(actor: @hans, title: "Anna Bergmann",   item_type: :person, content: "")
    @alt  = FileProxy.create(actor: @hans, title: "Alter Prokurist", item_type: :person, content: "")
    Affiliation.create!(person: @hsg,  organization: @org, role: "Geschäftsführer", primary: true)
    Affiliation.create!(person: @alt,  organization: @org, role: "Prokurist", end_at: 1.year.ago)
    @doc = Document.create!(kind: :brief, issuer_uuid: @org.uuid, creator_id: @hans.id)
  end

  def vorschlaege(q = "")
    get suggest_links_documents_path(kind: "signer", document_id: @doc.id, q: q)
    assert_response :success
    JSON.parse(@response.body)["items"]
  end

  # ── Vorschläge ──────────────────────────────────────────────────────────

  test "die aktiven Affiliations der Aussteller-Organisation stehen mit Funktion vorn" do
    items = vorschlaege
    assert_equal @hsg.uuid, items.first["slug"]
    assert_equal "Geschäftsführer", items.first["hint"]
    # Eine beendete Affiliation zählt nicht mehr: der Alte steht nur noch als
    # freie Person da — ohne Funktion, hinter den aktiven.
    alt = items.find { |i| i["slug"] == @alt.uuid }
    assert alt, "die freie Personenwahl bleibt möglich"
    assert_nil alt["hint"]
    assert items.index { |i| i["slug"] == @hsg.uuid } < items.index { |i| i["slug"] == @alt.uuid }
    assert items.any? { |i| i["slug"] == @anna.uuid }
  end

  test "Tippen filtert Affiliations und Personen gleichermassen" do
    items = vorschlaege("anna")
    assert_equal [@anna.uuid], items.map { |i| i["slug"] }
  end

  test "ist der Aussteller selbst eine Person, steht sie vorn" do
    @doc.update!(issuer_uuid: @hsg.uuid)
    assert_equal @hsg.uuid, vorschlaege.first["slug"]
  end

  test "Vorschlaege nennen keine Person, die der Nutzer nicht sehen darf" do
    gast = HumanActor.create!(name: "Gast", email: "gast-#{SecureRandom.hex(3)}@t.local",
                              password: "secretsecret", role: :guest)
    grant(gast, "KnowledgeItem", %w[read])
    grant(gast, "Task", %w[read])
    delete "/logout"
    post "/login", params: { email: gast.email, password: "secretsecret" }
    doc = Document.create!(kind: :brief, issuer_uuid: @org.uuid, creator_id: gast.id)

    get suggest_links_documents_path(kind: "signer", document_id: doc.id)
    assert_response :success
    items = JSON.parse(@response.body)["items"]
    refute items.any? { |i| i["slug"] == @hsg.uuid }
  end

  # ── Wählen: Person + Funktion in einem Klick, Funktion bleibt Text ──────

  test "die Wahl aus der Affiliation kopiert die Funktion als Text" do
    post link_document_path(@doc, field: "signer"), params: { value: @hsg.uuid },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :success
    @doc.reload
    assert_equal @hsg.uuid, @doc.signer_uuid
    assert_equal "Geschäftsführer", @doc.signer_role

    # Eingefroren: eine Beförderung ändert den Brief nicht mehr.
    Affiliation.find_by(person_uuid: @hsg.uuid).update!(role: "Vorstand")
    assert_equal "Geschäftsführer", @doc.reload.signer_role
  end

  test "eine freie Person kommt ohne Funktion, die Funktion ist danach frei setzbar" do
    post link_document_path(@doc, field: "signer"), params: { value: @anna.uuid },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_equal "", @doc.reload.signer_role.to_s

    patch "/documents/#{@doc.id}", params: { signer_role: "i. V." }
    assert_equal "i. V.", @doc.reload.signer_role
  end

  test "Loesen leert Person und Funktion" do
    @doc.update!(signer_uuid: @hsg.uuid, signer_role: "Geschäftsführer")
    post link_document_path(@doc, field: "signer"), params: { value: "" },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    @doc.reload
    assert_nil @doc.signer_uuid
    assert_equal "", @doc.signer_role
  end

  test "keine stille Vorbelegung: ohne Klick bleibt der Aussteller unter der Linie" do
    @hans.update!(person_ki_uuid: @hsg.uuid)
    get "/documents/#{@doc.id}"
    assert_response :success
    assert_nil @doc.reload.signer_uuid
    assert_includes @response.body, %(<div class="name">miolim UG (haftungsbeschränkt)</div>)
    refute_includes @response.body, %(<p class="din-signer-org">)
  end

  # ── Darstellung (DIN 5008) ──────────────────────────────────────────────

  test "mit Unterzeichner: Firma unter der Grussformel, Name und Funktion unter der Linie" do
    @doc.update!(signer_uuid: @hsg.uuid, signer_role: "Geschäftsführer")
    get "/documents/#{@doc.id}"
    assert_response :success
    body = @response.body
    assert_includes body, %(<p class="din-signer-org">miolim UG (haftungsbeschränkt)</p>)
    assert_includes body, %(<div class="name">Hans Siem Groth</div>)
    assert_includes body, %(<div class="role">Geschäftsführer</div>)
    assert body.index(%(<p class="din-signer-org">)) < body.index('class="din-signature'), "Firmenname steht VOR dem Unterschriftsraum"
  end

  test "unterschreibt eine Person fuer sich selbst, gibt es keine Firmenzeile" do
    @doc.update!(issuer_uuid: @hsg.uuid, signer_uuid: @hsg.uuid, signer_role: "Rechtsanwalt")
    get "/documents/#{@doc.id}"
    body = @response.body
    refute_includes body, %(<p class="din-signer-org">)
    assert_includes body, %(<div class="role">Rechtsanwalt</div>)
  end

  test "die NDA nennt Person, Funktion und Organisation" do
    nda = Document.create!(kind: :nda, issuer_uuid: @org.uuid, creator_id: @hans.id,
                           signer_uuid: @hsg.uuid, signer_role: "Geschäftsführer")
    get "/documents/#{nda.id}"
    assert_response :success
    body = @response.body
    assert_includes body, %(<div class="name">Hans Siem Groth</div>)
    assert_includes body, %(<div class="role">Geschäftsführer</div>)
    assert_includes body, I18n.t("documents.render.for_organization", name: "miolim UG (haftungsbeschränkt)")
  end

  # ── Werkbank ────────────────────────────────────────────────────────────

  test "die Werkbank zeigt das Unterzeichner-Feld erst mit Aussteller, das Rollenfeld erst mit Person" do
    ohne = Document.create!(kind: :brief, creator_id: @hans.id)
    get "/documents/#{ohne.id}/card"
    refute_includes @response.body, "document_signer_chip_#{ohne.id}"

    get "/documents/#{@doc.id}/card"
    assert_includes @response.body, "document_signer_chip_#{@doc.id}"
    refute_includes @response.body, "document_signer_role_#{@doc.id}"

    @doc.update!(signer_uuid: @hsg.uuid, signer_role: "Geschäftsführer")
    get "/documents/#{@doc.id}/card"
    assert_includes @response.body, "document_signer_role_#{@doc.id}"
    assert_includes @response.body, %(value="Geschäftsführer")
  end

  test "das Lastschriftmandat hat kein Unterzeichner-Feld" do
    mandat = Document.create!(kind: :lastschrift, issuer_uuid: @org.uuid, creator_id: @hans.id)
    get "/documents/#{mandat.id}/card"
    assert_response :success
    refute_includes @response.body, "document_signer_chip_#{mandat.id}"
  end

  # #2295 (Testaudit): Ausstellerwechsel. Vorher blieb der Unterzeichner samt
  # Funktion stehen — „Firma B" mit „X, Geschäftsführer" von Firma A.
  test "Ausstellerwechsel: Unterzeichner ohne Zugehoerigkeit zur neuen Firma wird geloescht" do
    org2 = FileProxy.create(actor: @hans, title: "Zweite GmbH", item_type: :organization, content: "")
    FileProxy.update(actor: @hans, knowledge_item: org2, issuer: true)
    @doc.update!(signer_uuid: @hsg.uuid, signer_role: "Geschäftsführer")

    post link_document_path(@doc), params: { field: "issuer", value: org2.uuid }
    @doc.reload
    assert_equal org2.uuid, @doc.issuer_uuid
    assert_nil @doc.signer_uuid, "X gehört nicht zur Zweiten GmbH"
    assert_equal "", @doc.signer_role.to_s
  end

  test "Ausstellerwechsel: gehoert die Person auch zur neuen Firma, wird nur die Funktion nachgezogen" do
    org2 = FileProxy.create(actor: @hans, title: "Zweite GmbH", item_type: :organization, content: "")
    FileProxy.update(actor: @hans, knowledge_item: org2, issuer: true)
    Affiliation.create!(person: @hsg, organization: org2, role: "Prokurist", primary: false)
    @doc.update!(signer_uuid: @hsg.uuid, signer_role: "Geschäftsführer")

    post link_document_path(@doc), params: { field: "issuer", value: org2.uuid }
    @doc.reload
    assert_equal @hsg.uuid, @doc.signer_uuid
    assert_equal "Prokurist", @doc.signer_role
  end
end
