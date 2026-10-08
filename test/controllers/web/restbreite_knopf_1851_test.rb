require "test_helper"

# #1851 (Hans): „Den Knopf an der Card gern zusätzlich; Icon: move-horizontal."
#
# Der Knopf rechnet einmal aus, was im Stapel gerade frei ist, und setzt das
# als Breite. Die Rechnung selbst prüft test/javascript/stack_restbreite.test.js;
# hier geht es darum, dass der Knopf an der Card ankommt — und zwar an jeder,
# die die gemeinsame Werkzeugleiste benutzt.
class RestbreiteKnopf1851Test < ActionDispatch::IntegrationTest
  setup do
    @actor = HumanActor.create!(name: "Hans", email: "rb-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
    %w[Task KnowledgeItem Topic].each { |r| grant(@actor, r, %w[read create update delete]) }
    post "/login", params: { email: @actor.email, password: "secretsecret" }
  end

  test "die Aufgaben-Card traegt den Knopf" do
    task = Task.create!(title: "Breite Aufgabe", creator: @actor, status: "open")
    get card_task_path(task)
    assert_response :success
    assert_includes @response.body, %(data-ui-icon="karte_restbreite")
    assert_includes @response.body, "click-&gt;blade-stack#aufRestbreite"
  end

  test "der Knopf traegt Beschriftung und Zweck" do
    task = Task.create!(title: "Beschriftet", creator: @actor, status: "open")
    get card_task_path(task)
    assert_includes @response.body, I18n.t("tasks.restbreite")
    assert_includes @response.body, I18n.t("tasks.restbreite_aria")
  end

  # Auf dem Handy ist ohnehin jede Card volle Breite (#224) — der Knopf hätte
  # dort keine Bedeutung und wird per CSS ausgeblendet.
  test "auf schmalen Schirmen ist der Knopf ausgeblendet" do
    task = Task.create!(title: "Mobil", creator: @actor, status: "open")
    get card_task_path(task)
    knopf = @response.body[/<button[^>]*data-ui-icon="karte_restbreite"[^>]*>/]
    assert knopf, "Knopf nicht gefunden"
    assert_includes knopf, "max-md:hidden"
  end

  # Die Werkzeugleiste ist der gemeinsame Ort (#868) — wer sie nutzt, bekommt
  # den Knopf, ohne ihn einzeln einzutragen.
  test "auch eine Wissens-Card bekommt ihn, ohne eigenen Eintrag" do
    ki = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Notiz zur Breite",
                               item_type: :note, creator: @actor,
                               file_path: "notes/breite-#{SecureRandom.hex(3)}.md",
                               content_hash: SecureRandom.hex(8))
    get "/knowledge_items/#{ki.uuid}/card"
    assert_response :success
    assert_includes @response.body, %(data-ui-icon="karte_restbreite")
  end
end
