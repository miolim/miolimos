require "test_helper"

# #2295 (Testaudit, Block e): „IBAN merken" am Überweisungs-Formular.
# Vorher: überschrieb die erste Bankverbindung des Kontakts (Ausstellerkonto,
# Mandatskonto), ließ den alten BIC an der neuen IBAN, und prüfte nicht, ob
# man den Kontakt sehen darf.
class GiroCodeSaveIban2295Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(name: "Hans", password: "secretsecret")
    @mia  = create_human(name: "Mia", role: :member, password: "secretsecret")
    [@hans, @mia].each { |u| CapabilityDefaults.grant_full!(u) }
    @org = FileProxy.create(actor: @hans, title: "Gemeindewerke", item_type: :organization, content: "")
    FileProxy.update(actor: @hans, knowledge_item: @org, issuer: true)   # Ausstellerin → Konto ist Zahlungsblock
    @alt = @org.bank_accounts.create!(iban: "DE02120300000000202051", bic: "BYLADEM1001", position: 1)
  end

  def login!(user)
    post "/login", params: { email: user.email, password: "secretsecret" }
  end

  test "Ausstellerin: neue IBAN kommt dazu, das Zahlungskonto bleibt samt BIC unberuehrt" do
    with_isolated_miolimos_base do
      login!(@hans)
      post "/ueberweisung/iban", params: { contact_uuid: @org.uuid, iban: "DE44 5001 0517 5407 3249 31", amount: "10", purpose: "x" }
      assert_response :redirect
      konten = @org.bank_accounts.reload.order(:position).to_a
      assert_equal 2, konten.size
      assert_equal ["DE02120300000000202051", "BYLADEM1001"], [konten.first.iban, konten.first.bic], "alte Verbindung unverändert"
      assert_equal "DE44500105175407324931", konten.last.iban
      assert_nil konten.last.bic, "kein geerbter BIC"
    end
  end

  test "Mandatskonto wird nicht umgeschrieben, einfacher Kontakt schon — ohne geerbten BIC (#1850)" do
    with_isolated_miolimos_base do
      login!(@hans)
      person = FileProxy.create(actor: @hans, title: "Schuldnerin", item_type: :person, content: "")
      konto  = person.bank_accounts.create!(iban: "DE02120300000000202051", bic: "BYLADEM1001", position: 1)
      mandat = Document.create!(kind: :brief, creator_id: @hans.id, debtor_bank_account_id: konto.id)
      post "/ueberweisung/iban", params: { contact_uuid: person.uuid, iban: "DE44500105175407324931" }
      assert_equal 2, person.bank_accounts.reload.count, "Mandatskonto bleibt, neue IBAN kommt dazu"
      assert_equal "DE02120300000000202051", konto.reload.iban
      assert mandat

      einfach = FileProxy.create(actor: @hans, title: "Einfacher Kontakt", item_type: :person, content: "")
      alt = einfach.bank_accounts.create!(iban: "DE02120300000000202051", bic: "BYLADEM1001", position: 1)
      post "/ueberweisung/iban", params: { contact_uuid: einfach.uuid, iban: "DE44500105175407324931" }
      assert_equal 1, einfach.bank_accounts.reload.count, "#1850: keine Dublette"
      assert_equal ["DE44500105175407324931", nil], [alt.reload.iban, alt.bic], "umgeschrieben, BIC nicht geerbt"
    end
  end

  test "gleiche IBAN: BIC wird ergaenzt, keine zweite Verbindung" do
    with_isolated_miolimos_base do
      login!(@hans)
      post "/ueberweisung/iban", params: { contact_uuid: @org.uuid, iban: "DE02120300000000202051", bic: "BYLADEM1002" }
      assert_equal 1, @org.bank_accounts.reload.count
      assert_equal "BYLADEM1002", @alt.reload.bic
    end
  end

  test "unsichtbarer Kontakt: 404 und nichts gespeichert" do
    with_isolated_miolimos_base do
      login!(@mia)
      assert_no_difference -> { BankAccount.count } do
        post "/ueberweisung/iban", params: { contact_uuid: @org.uuid, iban: "DE44500105175407324931" }
      end
      assert_response :not_found
      assert_equal "DE02120300000000202051", @alt.reload.iban
    end
  end
end
