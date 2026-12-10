require "test_helper"

# #2847 (aus immoOS #1738 übernommen; Hans dort): „Die Illustration würde ich
# gern im Hilfetext verwenden. Hilfetexte müsste dementsprechend auch Grafiken
# anzeigen können."
#
# Die Grafik ist ein winziges, synthetisches SVG aus den Test-Fixtures — das
# Verzeichnis wird für den Test umgebogen.
class HilfeBild1738Test < ActionDispatch::IntegrationTest
  setup do
    @vorher = HilfeBilder.verzeichnis
    HilfeBilder.verzeichnis = Rails.root.join("test/fixtures/files/hilfe_bilder")
    @hans = HumanActor.create!(name: "Hans", email: "hb-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    grant(@hans, "KnowledgeItem", %w[read create update])
    post "/login", params: { email: @hans.email, password: "secretsecret" }
  end

  teardown { HilfeBilder.verzeichnis = @vorher }

  test "die Grafik wird ausgeliefert — als Bild, ohne Skript" do
    get help_bild_path(name: "beispiel.svg")
    assert_response :success
    assert_equal "image/svg+xml", response.media_type
    assert_includes response.headers["Content-Security-Policy"], "default-src 'none'"
    assert_includes response.body.dup.force_encoding(Encoding::UTF_8), "Zwei Kästchen, verbunden"
  end

  test "nur, was im Bilder-Verzeichnis liegt und eine Bild-Endung hat" do
    get "/help/bilder/gibtsnicht.svg"
    assert_response :not_found
    get "/help/bilder/beispiel.rb"
    assert_response :not_found
    get "/help/bilder/..%2F..%2Fconfig%2Fdatabase.yml"
    assert_includes [400, 404], response.status
  end

  test ":bild:name: zeigt die Grafik im Hilfetext; Unbekanntes bleibt Text" do
    HelpCard.create!(key: "task", program_body: "Vorher\n\n:bild:beispiel:\n\n:bild:gibtsnicht:")
    get help_card_path(key: "task")
    assert_includes response.body, %(data-hilfe-bild="beispiel")
    assert_includes response.body, %(src="/help/bilder/beispiel.svg")
    assert_includes response.body, %(alt="Zwei Kästchen, verbunden")
    assert_includes response.body, ":bild:gibtsnicht:"
  end

  test "im Code-Beispiel bleibt der Marker Text" do
    HelpCard.create!(key: "task", program_body: "So schreibt man es: `:bild:beispiel:`")
    get help_card_path(key: "task")
    assert_not_includes response.body, %(data-hilfe-bild="beispiel")
    assert_includes response.body, ":bild:beispiel:"
  end
end
