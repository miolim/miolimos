require "test_helper"

# #2295 (Rest, Hans: „Bitte das liegen gebliebene noch umsetzen"):
#   1. Zahlungspflichten folgen dem Bruttobetrag, wenn eine Position geändert
#      oder gelöscht wird (vorher: Summe der Pflichten > Beleg, open_amount falsch).
#   2. Der WERT des Leistungszeitraums steht im Druck (bisher nur die Bezeichnung geprüft).
#   3. Ein Aussteller ohne jede Steuernummer/USt-IdNr bekommt eine Warnung (§ 14 UStG).
class RechnungReste2295Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "rr-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Task Invoice InvoiceLine KnowledgeItem Topic].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @issuer = FileProxy.create(actor: @hans, title: "miolim UG", item_type: :organization, content: "")
    FileProxy.update(actor: @hans, knowledge_item: @issuer, issuer: true)
    @inv  = Invoice.create!(kind: :rechnung, issuer_uuid: @issuer.uuid)
    @l1   = @inv.invoice_lines.create!(description: "Beratung", quantity: 1, unit_price: 100, tax_rate: 19)
    @l2   = @inv.invoice_lines.create!(description: "Fahrt",    quantity: 1, unit_price: 50,  tax_rate: 19)
  end

  def pflicht!(amount, settled: 0)
    @inv.payment_obligations.create!(amount: amount, settled_amount: settled, announced_by: @inv,
                                     position: @inv.payment_obligations.count + 1)
  end

  def kopf = { "Accept" => "text/vnd.turbo-stream.html" }

  test "Zahlungspflicht folgt dem Brutto bei Aenderung und Loeschung einer Position" do
    assert_equal 178.50, @inv.gross_total
    p = pflicht!(178.50)

    patch "/invoice_lines/#{@l1.id}", params: { unit_price: "200" }, headers: kopf
    assert_response :success
    assert_equal 297.50, @inv.reload.gross_total
    assert_equal 297.50, p.reload.amount, "Pflicht wächst mit"
    assert_equal 297.50, @inv.open_amount

    delete "/invoice_lines/#{@l2.id}", headers: kopf
    assert_equal 238.00, @inv.reload.gross_total
    assert_equal 238.00, p.reload.amount, "Pflicht schrumpft mit"
  end

  test "Beglichenes bleibt: Differenz geht nur in die letzte offene Pflicht, nie unter das Bezahlte" do
    bezahlt = pflicht!(100, settled: 100)
    offen   = pflicht!(78.50)
    delete "/invoice_lines/#{@l1.id}", headers: kopf          # Brutto 178,50 → 59,50
    assert_equal 100, bezahlt.reload.amount, "beglichene Pflicht unverändert"
    assert_equal 0, @inv.payment_obligations.reload.where(id: offen.id).count, "offene Pflicht wäre negativ → weg"
    # Summe der Pflichten (100) ist jetzt > Brutto (59,50): das ist die Wahrheit
    # über Bezahltes und wird nicht verfälscht.
    assert_equal 100, @inv.payment_obligations.sum(:amount)
  end

  test "ohne Zahlungspflichten passiert nichts, fremd angekuendigte bleiben" do
    delete "/invoice_lines/#{@l2.id}", headers: kopf
    assert_empty @inv.payment_obligations.reload

    fremd = Invoice.create!(kind: :rechnung)
    @inv.payment_obligations.create!(amount: 119, announced_by: fremd, position: 1)
    patch "/invoice_lines/#{@l1.id}", params: { unit_price: "10" }, headers: kopf
    assert_equal [119], @inv.payment_obligations.reload.pluck(:amount).map(&:to_f)
  end

  test "Leistungszeitraum steht mit Wert im Druck" do
    @inv.update!(service_start: Date.new(2026, 5, 1), service_end: Date.new(2026, 5, 31))
    get "/invoices/#{@inv.id}"
    assert_response :success
    erwartet = "#{I18n.l(Date.new(2026, 5, 1), format: :default)} – #{I18n.l(Date.new(2026, 5, 31), format: :default)}"
    assert_includes @response.body, erwartet
  end

  # Die Warnung steht im Infoblock der CARD (nicht im Druck) — wie die
  # Warnung zu ausgeblendeten Pflichtangaben aus #1706.
  test "Aussteller ohne Steuernummer und USt-IdNr: Warnung auf der Card; mit Kennung keine" do
    get "/invoices", params: { stack: "list:invoices,invoice:#{@inv.id}" }
    assert_response :success
    assert_includes @response.body, "Fehlt: Pflichtangabe nach § 14 UStG"

    @issuer.identifiers.create!(label: "Steuernummer", value: "12/345/67890", position: 0)
    get "/invoices", params: { stack: "list:invoices,invoice:#{@inv.id}" }
    refute_includes @response.body, "Fehlt: Pflichtangabe nach § 14 UStG"
  end
end
