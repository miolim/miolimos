require "test_helper"

# immoOS #1666 (Hans: „a) bitte"): Wer eine Programm-Erklärung ändern darf,
# sieht in der Hilfe-Card, dass sein Stand noch nicht im Programm steht — also
# noch nicht bei den anderen Instanzen ist.
class HilfeRueckstand1666Test < ActionDispatch::IntegrationTest
  setup do
    @vorher = HelpCardSync.verzeichnis
    @verzeichnis = Rails.root.join("tmp/test_help_#{SecureRandom.hex(4)}")
    HelpCardSync.verzeichnis = @verzeichnis
    FileUtils.mkdir_p(@verzeichnis)

    @admin = actor("admin", :admin)
    @mitarbeiter = actor("mitarbeiter", :member)
  end

  teardown do
    FileUtils.rm_rf(@verzeichnis)
    HelpCardSync.verzeichnis = @vorher
  end

  def actor(name, rolle)
    HumanActor.create!(name: name, email: "#{name}-#{SecureRandom.hex(3)}@t.local",
                       password: "secretsecret", role: rolle).tap do |a|
      grant(a, "KnowledgeItem", %w[read create update])
    end
  end

  def anmelden(actor) = post("/login", params: { email: actor.email, password: "secretsecret" })

  def datei(key) = @verzeichnis.join(HelpCardSync.dateiname(key))

  VOR_ORT = 'data-hilfe-stand="vor_ort_geaendert"'.freeze
  NUR_HIER = 'data-hilfe-stand="nur_datenbank"'.freeze

  test "abgeglichen: kein Hinweis" do
    HelpCard.fuer("property").update!(program_body: "So geht es.")
    HelpCardSync.export!

    anmelden(@admin)
    get help_card_path(key: "property")
    assert_not_includes @response.body, "data-hilfe-stand"
  end

  test "nach dem Aendern im Programm steht der Hinweis sofort in der Antwort — und verschwindet mit dem Export" do
    HelpCard.fuer("property").update!(program_body: "So geht es.")
    HelpCardSync.export!

    anmelden(@admin)
    patch help_path(key: "property"), params: { bereich: "program", text: "So geht es jetzt." }
    assert_includes @response.body, VOR_ORT
    assert_includes @response.body, I18n.t("hilfe.rueckstand.vor_ort_geaendert")

    HelpCardSync.export!
    get help_card_path(key: "property")
    assert_not_includes @response.body, "data-hilfe-stand"
  end

  test "eine Erklaerung ohne Datei ist nur auf dieser Instanz" do
    HelpCard.fuer("list:properties").update!(program_body: "Nur hier geschrieben.")

    anmelden(@admin)
    get help_card_path(key: "list:properties")
    assert_includes @response.body, NUR_HIER
    assert_includes @response.body, I18n.t("hilfe.rueckstand.nur_datenbank")
  end

  test "liefert das Programm den neueren Text, ist nichts zu tun — kein Hinweis" do
    HelpCard.fuer("property").update!(program_body: "Alt.")
    HelpCardSync.export!
    datei("property").write("Neu aus dem Repository.\n")

    assert_equal :programm_neuer, HelpCardSync.stand(HelpCard.fuer("property"))
    anmelden(@admin)
    get help_card_path(key: "property")
    assert_not_includes @response.body, "data-hilfe-stand"
  end

  test "wer die Erklaerung nicht aendern darf, sieht den Hinweis nicht" do
    HelpCard.fuer("property").update!(program_body: "Nur hier geschrieben.")

    anmelden(@mitarbeiter)
    get help_card_path(key: "property")
    assert_includes @response.body, "Nur hier geschrieben."
    assert_not_includes @response.body, "data-hilfe-stand"
  end

  test "die Abfrage des Agenten und der Hinweis in der Card sagen dasselbe" do
    HelpCard.fuer("property").update!(program_body: "Alt.")
    HelpCardSync.export!
    HelpCard.fuer("property").update!(program_body: "Vor Ort neu.")
    HelpCard.fuer("building").update!(program_body: "Nie exportiert.")

    b = HelpCardSync.rueckstand
    assert_equal ["property"], b[:vor_ort_geaendert]
    assert_equal ["building"], b[:nur_datenbank]
    assert_equal :vor_ort_geaendert, HelpCardSync.stand(HelpCard.fuer("property"))
    assert_equal :nur_datenbank, HelpCardSync.stand(HelpCard.fuer("building"))
    assert_nil HelpCardSync.stand(HelpCard.fuer("unit")), "ohne Erklärung gibt es nichts abzugleichen"
  end
end
