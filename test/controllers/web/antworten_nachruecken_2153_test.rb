require "test_helper"

# #2153 (Hans): „Will man die drittletzte Antwort anschauen, muss man aber alle
# älteren Antworten ausklappen." — Die eingeklappte Gruppe soll nachrücken.
#
# Das Nachrücken selbst ist JS (geprüft in test/javascript/
# antworten_nachruecken.test.js). Hier wird geprüft, was der Server dafür
# liefern MUSS — und das ist nicht wenig:
#   1. jede ältere Antwort als EIGENER, einzeln versteckter Eintrag;
#      vorher lagen alle gemeinsam in einem versteckten Block, einzeln
#      einblenden war dadurch unmöglich;
#   2. die Zahl der Älteren und der Speicher-Schlüssel am Listenelement;
#   3. alle Antworten weiter im Markup (sonst bräuchte das Nachrücken einen
#      Server-Umweg, und die Nummerierung aus #2066 fiele auseinander).
class AntwortenNachruecken2153Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2153-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor KnowledgeItem].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @task = Task.create!(title: "Verlauf", creator: @hans, status: "open")
    # Fünf Antworten: drei ältere, dann die letzten zwei.
    @antworten = 5.times.map { |i| antwort("Antwort #{i + 1}", 50 - i * 10) }
  end

  def antwort(text, minuten_her, eltern: nil)
    ki = KnowledgeItem.create!(
      uuid: SecureRandom.uuid, title: text, item_type: :reply, creator: @hans,
      file_path: "knowledge/replies/#{SecureRandom.hex(4)}.md", content_hash: "h",
      body: text, published_at: minuten_her.minutes.ago,
      **(eltern ? { parent_type: "KnowledgeItem", parent_uuid: eltern.uuid }
                : { parent_type: "Task", parent_id_int: @task.id })
    )
    ki.update_columns(created_at: minuten_her.minutes.ago)
    ki
  end

  def liste
    get "/tasks/#{@task.id}/replies"
    assert_response :ok
    @response.body
  end

  test "die Liste traegt den Regler mit Anzahl und Schluessel" do
    body = liste
    # Fenster statt „bis zum ersten >" — in `toggled->` steckt selbst ein >,
    # daran hat meine erste Fassung des Tests das Tag abgeschnitten.
    ul = body[/<ul id="task_replies_list_#{@task.id}"[\s\S]{0,400}/]
    assert ul, "Listenelement nicht gefunden"
    assert_includes ul, 'data-controller="antworten-nachruecken"'
    assert_includes ul, 'data-antworten-nachruecken-anzahl-value="3"',
                    "drei aeltere Antworten bei fuenf insgesamt"
    assert_includes ul, "data-antworten-nachruecken-schluessel-value=\"task.#{@task.id}.replies.offen\""
    assert_includes ul, "disclosure:toggled->antworten-nachruecken#geklappt",
                    "ohne das Ereignis rueckt nichts nach"
  end

  # Der Kern der Änderung. Steht hier wieder ein gemeinsamer Verstecker,
  # ist das Nachrücken tot, ohne dass irgendetwas anderes auffällt.
  test "jede aeltere Antwort ist ein eigener, einzeln versteckter Eintrag" do
    body = liste
    aeltere = @antworten.first(3)
    aeltere.each do |reply|
      zeile = body[/<li id="reply_#{reply.uuid}"[^>]*>/m]
      assert zeile, "Eintrag fuer #{reply.body} fehlt"
      assert_includes zeile, "hidden", "aeltere Antwort muss einzeln versteckt sein"
    end
  end

  test "die letzten zwei sind nicht versteckt" do
    body = liste
    @antworten.last(2).each do |reply|
      zeile = body[/<li id="reply_#{reply.uuid}"[^>]*>/m]
      assert zeile, "Eintrag fehlt"
      assert_not_includes zeile, "hidden", "die letzten zwei stehen offen da"
    end
  end

  # Ohne das wäre das Nachrücken ein Server-Umweg und #2066 (Nummern aus dem
  # ganzen Verlauf) ginge kaputt.
  test "alle Antworten stehen im Markup" do
    body = liste
    @antworten.each { |r| assert_includes body, "reply_#{r.uuid}" }
    assert_includes body, "5/5"
    assert_includes body, "1/5"
  end

  test "die Kopfzeile nennt die Zahl der Aelteren und klappt alle auf" do
    body = liste
    assert_includes body, 'data-antworten-nachruecken-target="kopf"'
    assert_includes body, "click-&gt;antworten-nachruecken#alle"
    assert_includes body, 'data-antworten-nachruecken-target="beschriftung"'
    assert_includes body, I18n.t("js.antworten.aeltere", count: 3)
  end

  # Server und Browser nehmen denselben Satz — sonst steht nach dem ersten
  # Klick eine andere Formulierung da als beim Rendern.
  test "die Beschriftung kommt aus dem js-Namensraum, de und en" do
    assert_equal "Ältere Antworten (3)", I18n.t("js.antworten.aeltere", count: 3, locale: :de)
    assert_equal "Ältere Antwort (1)",   I18n.t("js.antworten.aeltere", count: 1, locale: :de)
    assert_equal "Older replies (3)",    I18n.t("js.antworten.aeltere", count: 3, locale: :en)
    assert_equal "Older reply (1)",      I18n.t("js.antworten.aeltere", count: 1, locale: :en)
  end

  # R2 (Hans): „Es sollte aber dann weiterhin die Möglichkeit geben, ältere
  # Antworten in einer Gruppe zusammen einzuklappen." Vorher verschwand die
  # Kopfzeile, sobald nichts mehr übrig war — eine Einbahnstraße.
  test "die Kopfzeile traegt beide Schalter: alle zeigen und wieder einklappen" do
    body = liste
    assert_includes body, 'data-antworten-nachruecken-target="zaehler"'
    assert_includes body, 'data-antworten-nachruecken-target="einklappen"'
    assert_includes body, "click-&gt;antworten-nachruecken#keine"
    assert_includes body, I18n.t("js.antworten.einklappen")

    # Beim Rendern ist nichts herausgeholt: der Weg zurueck ist verborgen,
    # der Zaehler steht da. Den Rest entscheidet der Regler im Browser.
    zurueck = body[/<button[^>]*data-antworten-nachruecken-target="einklappen"[\s\S]{0,200}/]
    assert zurueck, "Einklapp-Schalter nicht gefunden"
    assert_includes zurueck, "hidden"
  end

  # R3 (Hans): „Nur wenn alle ausgeklappt sind, ‚ältere Antworten einklappen‘
  # schreiben." Zwei Zustaende, zwei Beschriftungen: Solange der Zaehler
  # daneben steht, sagt er schon, worum es geht, und das kurze Wort genuegt.
  # Ist er weg, muss der Schalter es selbst sagen.
  test "beide Einklapp-Beschriftungen gibt es auf deutsch und englisch" do
    assert_equal "einklappen",                  I18n.t("js.antworten.einklappen", locale: :de)
    assert_equal "Ältere Antworten einklappen", I18n.t("js.antworten.einklappen_alle", locale: :de)
    assert_equal "collapse",                    I18n.t("js.antworten.einklappen", locale: :en)
    assert_equal "Collapse older replies",      I18n.t("js.antworten.einklappen_alle", locale: :en)
  end

  # Der Regler tauscht nur dieses Feld aus; fehlt es, schreibt er ueber den
  # ganzen Knopfinhalt und das Katalog-Markup von ui_button geht verloren.
  test "der Einklapp-Schalter hat ein eigenes Feld fuer das Wort" do
    body = liste
    knopf = body[/<button[^>]*data-antworten-nachruecken-target="einklappen"[\s\S]{0,400}/]
    assert knopf, "Schalter nicht gefunden"
    assert_includes knopf, "data-wort"
  end

  # #2290 (Hans): Die Kopfzeile trägt jetzt auch „Texte anzeigen" — darum
  # steht sie schon bei zwei Antworten (ohne ältere), erst bei einer nicht.
  test "ohne aeltere Antworten: Kopfzeile ab zwei Antworten, mit Texte anzeigen" do
    @antworten.first(3).each(&:destroy!)
    body = liste
    assert_includes body, 'data-antworten-nachruecken-anzahl-value="0"'
    assert_includes body, 'data-antworten-nachruecken-target="kopf"'
    assert_includes body, 'data-antworten-nachruecken-target="texte"'

    @antworten.fourth.destroy!
    assert_not_includes liste, 'data-antworten-nachruecken-target="kopf"'
  end

  # Dieselbe Anzeige gilt für Wissenseinträge; die Regel stand vorher in
  # beiden Listen getrennt (und zweimal tot in den Section-Partials).
  test "der Wissenseintrag-Verlauf nutzt denselben Stapel" do
    ki = KnowledgeItem.create!(
      uuid: SecureRandom.uuid, title: "Thema 2153", body: "Text", item_type: :doc,
      creator: @hans, file_path: "knowledge/notes/t2153.md", content_hash: "h"
    )
    3.times { |i| antwort("KI-Antwort #{i + 1}", 30 - i * 10, eltern: ki) }
    get "/knowledge_items/#{ki.uuid}/replies"
    assert_response :ok
    assert_includes @response.body, 'data-controller="antworten-nachruecken"'
    assert_includes @response.body, 'data-antworten-nachruecken-anzahl-value="1"'
    assert_includes @response.body, "data-antworten-nachruecken-schluessel-value=\"ki.#{ki.uuid}.replies.offen\""
  end
end
