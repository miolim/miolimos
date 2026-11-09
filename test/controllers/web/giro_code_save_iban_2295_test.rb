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
    @alt = @org.bank_accounts.create!(iban: "DE02120300000000202051", bic: "BYLADEM1001", position: 1)
  end

  def login!(user)
    post "/login", params: { email: user.email, password: "secretsecret" }
  end

  test "neue IBAN kommt dazu, die alte Verbindung bleibt samt BIC unberuehrt" do
    with_isolated_miolimos_base do
      login!(@hans)
      post "/ueberweisung/iban", params: { contact_uuid: @org.uuid, iban: "DE02 5001 0517 5407 3249 31", amount: "10", purpose: "x" }
      assert_response :redirect
      konten = @org.bank_accounts.reload.order(:position).to_a
      assert_equal 2, konten.size
      assert_equal ["DE02120300000000202051", "BYLADEM1001"], [konten.first.iban, konten.first.bic], "alte Verbindung unverändert"
      assert_equal "DE02500105175407324931", konten.last.iban
      assert_nil konten.last.bic, "kein geerbter BIC"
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
        post "/ueberweisung/iban", params: { contact_uuid: @org.uuid, iban: "DE02500105175407324931" }
      end
      assert_response :not_found
      assert_equal "DE02120300000000202051", @alt.reload.iban
    end
  end
end
