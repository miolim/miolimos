require "test_helper"

# #1850 (aus immoOS #1491, Hans): „Irgendwann hatten wir die IBAN aus den
# IDs/Kennungen entfernt, damit sie nur noch als Bankverbindung erfasst werden.
# Das hat sich aber wieder eingeschlichen."
#
# Zweimal entfernt, zweimal zurückgekommen — weil die Regel an jeder
# Schreibstelle einzeln befolgt werden musste. Jetzt steht sie am Modell, wo
# keine vorbeikommt.
class IdentifierIban1850Test < ActiveSupport::TestCase
  setup do
    actor = HumanActor.create!(name: "Hans", email: "id-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @kontakt = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Beispiel GmbH",
                                     item_type: :organization, creator: actor,
                                     file_path: "organizations/beispiel-#{SecureRandom.hex(3)}.md",
                                     content_hash: SecureRandom.hex(8))
  end

  def kennung(label) = Identifier.new(knowledge_item_uuid: @kontakt.uuid, label: label, value: "DE02120300000000202051")

  test "eine Kennung mit IBAN im Namen wird abgelehnt" do
    k = kennung("IBAN")
    assert_not k.valid?
    assert_includes k.errors[:label], I18n.t("activerecord.errors.messages.iban_als_bankverbindung")
  end

  test "auch Schreibweisen mit Zeichen dazwischen" do
    [ "iban", "I.B.A.N.", "IBAN (Geschäftskonto)", "Haupt-IBAN", "iban:" ].each do |label|
      assert_not kennung(label).valid?, "#{label} muss abgelehnt werden"
    end
  end

  test "andere Kennungen bleiben erlaubt" do
    [ "USt-IdNr", "Steuernummer", "Kundennummer", "BIC", "Gläubiger-Identifikationsnummer" ].each do |label|
      assert kennung(label).valid?, "#{label} muss erlaubt bleiben — Fehler: #{kennung(label).errors.full_messages}"
    end
  end

  # Die Vorschlagsliste im Editor war selbst die Einladung, es falsch zu machen.
  test "IBAN steht nicht mehr in der Vorschlagsliste" do
    assert_not_includes Identifier::TYPE_SUGGESTIONS, "IBAN"
    assert_includes Identifier::TYPE_SUGGESTIONS, "USt-IdNr", "die übrigen Vorschläge bleiben"
  end

  test "der Suchfilter findet IBAN-Kennungen für die Bestandsprüfung" do
    k = kennung("IBAN")
    k.save!(validate: false)   # Altbestand, vor der Regel entstanden
    assert_includes Identifier.ibans, k
  end

  test "iban_label? erkennt nur echte IBAN-Beschriftungen" do
    assert Identifier.iban_label?("IBAN")
    assert Identifier.iban_label?("i b a n")
    assert_not Identifier.iban_label?("Kundennummer")
    assert_not Identifier.iban_label?("BIC")
    assert_not Identifier.iban_label?(nil)
  end
end
