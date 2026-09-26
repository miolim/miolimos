require "test_helper"

# #1737 (aus immoOS #1734) (Hans): Entwurf und Veröffentlichung von Hilfetexten — der Weg
# über das Repository. Veröffentlicht liegt in db/help/, Entwürfe in
# db/help/entwuerfe/. Vor Ort Veröffentlichtes, Verworfenes und Geändertes
# darf kein Import überfahren.
class HilfeEntwurfSync1734Test < ActiveSupport::TestCase
  setup do
    @vorher = HelpCardSync.verzeichnis
    @verzeichnis = Rails.root.join("tmp/test_help_#{SecureRandom.hex(4)}")
    HelpCardSync.verzeichnis = @verzeichnis
    FileUtils.mkdir_p(HelpCardSync.entwurf_verzeichnis)
    @hans = HumanActor.create!(name: "Hans", email: "he-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
  end

  teardown do
    FileUtils.rm_rf(@verzeichnis)
    HelpCardSync.verzeichnis = @vorher
  end

  def veroeffentlicht(key, text) = @verzeichnis.join(HelpCardSync.dateiname(key)).write("#{text}\n")
  def entwurf(key, text) = HelpCardSync.entwurf_verzeichnis.join(HelpCardSync.dateiname(key)).write("#{text}\n")
  def entwurf_datei(key) = HelpCardSync.entwurf_verzeichnis.join(HelpCardSync.dateiname(key))
  def karte(key) = HelpCard.find_by!(key: key)

  test "ein Entwurf aus dem Repository überschreibt die veröffentlichte Fassung nicht" do
    veroeffentlicht("task", "Alt")
    HelpCardSync.import!
    entwurf("task", "Neu")
    HelpCardSync.import!

    assert_equal "Alt", karte("task").program_body
    assert_equal "Neu", karte("task").entwurf_body
  end

  test "d): fehlt die veröffentlichte Datei, wird der unveränderte Text zum Entwurf" do
    veroeffentlicht("task", "Von mir")
    HelpCardSync.import!
    @verzeichnis.join(HelpCardSync.dateiname("task")).delete
    entwurf("task", "Von mir")
    HelpCardSync.import!

    assert_nil karte("task").program_body, "andere sehen ihn nicht mehr"
    assert_equal "Von mir", karte("task").entwurf_body
  end

  test "d): ein vor Ort geänderter Text bleibt veröffentlicht" do
    veroeffentlicht("task", "Von mir")
    HelpCardSync.import!
    karte("task").update!(program_body: "Von Hans überarbeitet")
    @verzeichnis.join(HelpCardSync.dateiname("task")).delete
    entwurf("task", "Von mir")
    HelpCardSync.import!

    assert_equal "Von Hans überarbeitet", karte("task").program_body
  end

  test "vor Ort veröffentlicht: der nächste Import bringt den Entwurf nicht zurück, der Export räumt ihn weg" do
    entwurf("task", "Neu")
    HelpCardSync.import!
    k = karte("task")
    k.veroeffentlichen
    k.save!

    HelpCardSync.import!
    assert_not karte("task").entwurf?
    assert_includes HelpCardSync.rueckstand[:vor_ort_geaendert].join, "task"

    HelpCardSync.export!
    assert_not entwurf_datei("task").exist?
    assert_equal "Neu\n", @verzeichnis.join(HelpCardSync.dateiname("task")).read
  end

  test "vor Ort verworfen: bleibt verworfen" do
    veroeffentlicht("task", "Alt")
    entwurf("task", "Neu")
    HelpCardSync.import!
    k = karte("task")
    k.entwurf_verwerfen
    k.save!

    HelpCardSync.import!
    assert_not karte("task").entwurf?
    assert_equal "Alt", karte("task").program_body
  end

  test "ist die Entwurfsdatei weg, verschwindet der unveränderte Entwurf auch auf den anderen Instanzen" do
    veroeffentlicht("task", "Alt")
    entwurf("task", "Neu")
    HelpCardSync.import!
    # Auf der anderen Instanz veröffentlicht, exportiert, ausgerollt:
    entwurf_datei("task").delete
    veroeffentlicht("task", "Neu")
    HelpCardSync.import!

    assert_equal "Neu", karte("task").program_body
    assert_not karte("task").entwurf?
  end

  test "„Als Entwurf speichern“ vor Ort: meldet sich, der Export schreibt die Datei" do
    k = HelpCard.create!(key: "task", program_body: "Alt")
    HelpCardSync.export!
    k.entwurf_speichern("Überarbeitet", @hans)
    k.save!

    assert_includes HelpCardSync.rueckstand[:nur_datenbank].join, "task"
    HelpCardSync.export!
    assert_equal "Überarbeitet\n", entwurf_datei("task").read
    assert_equal "Alt\n", @verzeichnis.join(HelpCardSync.dateiname("task")).read
  end

  test "ein Entwurf gleich der veröffentlichten Fassung ist keiner" do
    veroeffentlicht("task", "Gleich")
    entwurf("task", "Gleich")
    HelpCardSync.import!

    assert_not karte("task").entwurf?
  end
end
