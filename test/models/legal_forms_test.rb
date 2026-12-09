require "test_helper"

# #1057: Rechtsform-Katalog für Organisationen.
# #1610 (Hans): „GmbH & Co. KG als Rechtsform für Organisationen ergänzen."
class LegalFormsTest < ActiveSupport::TestCase
  test "GmbH & Co. KG ist eine gültige Rechtsform" do
    assert LegalForms.valid?("gmbh_co_kg")
    assert_not LegalForms.valid?("gmbh & co. kg"), "gespeichert wird der Schlüssel, nicht die Anzeige"
  end

  test "jede Rechtsform hat eine Bezeichnung in allen Sprachen" do
    I18n.available_locales.each do |locale|
      LegalForms::OPTIONS.each do |option|
        key = "knowledge.legal_forms.#{option}"
        assert I18n.exists?(key, locale), "#{locale}: #{key} fehlt"
      end
    end
  end

  test "die Anzeige lautet GmbH & Co. KG" do
    assert_equal "GmbH & Co. KG", I18n.t("knowledge.legal_forms.gmbh_co_kg", locale: :de)
    assert_equal "GmbH & Co. KG", I18n.t("knowledge.legal_forms.gmbh_co_kg", locale: :en)
  end

  # #2842 (aus immoOS #2375 übernommen): eGbR als eigene Rechtsform, direkt
  # hinter der GbR.
  test "eGbR steht hinter der GbR" do
    assert LegalForms.valid?("egbr")
    assert_equal LegalForms::OPTIONS.index("gbr") + 1, LegalForms::OPTIONS.index("egbr")
    assert_equal "eGbR", I18n.t("knowledge.legal_forms.egbr", locale: :de)
    assert_equal "eGbR", I18n.t("knowledge.legal_forms.egbr", locale: :en)
  end
end
