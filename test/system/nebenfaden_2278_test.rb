require "application_system_test_case"

# #2278 (Hans): Nebenfaden an einer Antwort. Im Gespräch steht davon eine Zeile
# „↳ Nebenfaden · N"; aufgeklappt erscheinen die Antworten auf diese Antwort
# samt Eingabefeld. „Nebenfrage hier stellen" öffnet ihn auch, wenn es noch
# keinen gibt.
class Nebenfaden2278Test < ApplicationSystemTestCase
  setup do
    @hans = create_human
    %w[Task KnowledgeItem Topic].each { |rt| grant(@hans, rt, %w[read create update]) }
    login_as(@hans)
    @task = Task.create!(title: "Nebenfaden-Probe", creator: @hans, assignee: @hans, status: :open)
    @erste  = antwort!("Erste Antwort im Hauptstrom.", parent: @task)
    @zweite = antwort!("Zweite Antwort im Hauptstrom.", parent: @task)
    antwort!("Seitenbemerkung zur zweiten.", parent: @zweite)
  end

  def antwort!(text, parent:)
    reply = FileProxy.create(actor: @hans, title: "R", item_type: :reply, content: text,
                             topics: [], contacts: [], tags: [])
    spalten = parent.is_a?(Task) ? { parent_type: "Task", parent_id_int: parent.id }
                                 : { parent_type: "KnowledgeItem", parent_uuid: parent.uuid }
    reply.update_columns(title: nil, published_at: Time.current, **spalten)
    reply
  end

  def karte(reply) = find("#reply_#{reply.uuid}")

  test "bestehender Nebenfaden: eine Zeile mit Zahl, aufgeklappt mit Inhalt" do
    visit "/tasks?stack=task:#{@task.id}"
    within(karte(@zweite)) do
      assert_text "Nebenfaden"
      assert_selector "#knowledge_replies_count_#{@zweite.uuid}", text: "· 1"
      assert_no_text "Seitenbemerkung zur zweiten."
      find("[data-ui-icon='nebenfaden_klappen']").click
      assert_text "Seitenbemerkung zur zweiten.", wait: 10
    end
    # Die erste Antwort hat keinen Nebenfaden — keine Zeile.
    assert_no_selector "#reply_#{@erste.uuid} #knowledge_replies_count_#{@erste.uuid}", visible: true
  end

  test "Nebenfrage stellen: Eingabe erscheint, Absenden legt die Antwort im Nebenfaden an" do
    visit "/tasks?stack=task:#{@task.id}"
    erste = karte(@erste)
    erste.find("[data-ui-icon='nebenfrage_stellen']", match: :first).click
    within(erste) do
      editor = find("#nebenfaden_inhalt_#{@erste.uuid} .cm-content", wait: 10)
      editor.send_keys("Wie war das gemeint?")
      find("#nebenfaden_inhalt_#{@erste.uuid} button[type=submit][value='']").click
      assert_text "Wie war das gemeint?", wait: 10
    end
    # #2296/#2301 (Fund von immoos_builder beim Upstream-Merge): `assert_text`
    # oben trifft schon den Text IM Editor — er steht da, bevor das Absenden
    # beim Server ankam. Unter Last fragte die Zeile hier deshalb zu früh.
    # Auf den Datensatz selbst warten, nicht auf ein sichtbares Wort.
    neu = nil
    Timeout.timeout(10) do
      sleep 0.1 until (neu = KnowledgeItem.replies.find_by(parent_type: "KnowledgeItem", parent_uuid: @erste.uuid))
    rescue Timeout::Error
      nil
    end
    assert neu, "Antwort hängt an der ersten Antwort"
    assert_equal @task, neu.faden_aufgabe
    assert neu.published_at
    # Der Hauptstrom hat weiterhin nur zwei Antworten.
    assert_equal 2, @task.replies.count
  end

  # Klapp-Ereignisse steigen auf: Das Auf-/Zuklappen eines Nebenfadens darf den
  # Antwort-Stapel (#2153) nicht nachrücken lassen — sonst tauchen ältere
  # Antworten auf, obwohl man nur den Nebenfaden geöffnet hat.
  test "Nebenfaden klappen laesst den Antwort-Stapel nicht nachruecken" do
    dritte = antwort!("Dritte Antwort.", parent: @task)
    vierte = antwort!("Vierte Antwort.", parent: @task)
    antwort!("Nebenbemerkung zur dritten.", parent: dritte)
    visit "/tasks?stack=task:#{@task.id}"
    versteckt = -> { page.evaluate_script("document.querySelectorAll('#task_replies_list_#{@task.id} > li[id^=reply_][hidden]').length") }
    assert_equal 2, versteckt.call, "Vorbedingung: zwei ältere Antworten eingeklappt"
    karte(dritte).find("[data-ui-icon='nebenfrage_stellen']", match: :first).click
    within(karte(dritte)) { assert_text "Nebenbemerkung zur dritten.", wait: 10 }
    2.times do
      karte(dritte).find("[data-ui-icon='nebenfaden_klappen']", match: :first).click
      sleep 0.2
    end
    assert_equal 2, versteckt.call, "der Stapel blieb, wie er war"
    assert vierte
  end

  # #2278 R2 (Hans): „Ich möchte begonnene leere Nebenfäden wieder löschen
  # können." Verwerfen blendet die Zeile aus und löscht den ungesendeten Text;
  # gespeichert wird nichts.
  test "leeren Nebenfaden verwerfen" do
    visit "/tasks?stack=task:#{@task.id}"
    erste = karte(@erste)
    erste.find("[data-ui-icon='nebenfrage_stellen']", match: :first).click
    within(erste) do
      find("#nebenfaden_inhalt_#{@erste.uuid} .cm-content", wait: 10).send_keys("doch nicht")
      sleep 0.6 # Entwurfs-Speicher (draft-persist) schreibt verzögert
      assert_equal "doch nicht", page.evaluate_script("localStorage.getItem('draft:reply.ki.#{@erste.uuid}.body')"),
                   "Vorbedingung: der ungesendete Text liegt im Entwurfs-Speicher"
      find("[data-ui-icon='nebenfaden_verwerfen']").click
      assert_no_selector "[data-ui-icon='nebenfaden_klappen']", visible: true
    end
    assert_nil page.evaluate_script("localStorage.getItem('draft:reply.ki.#{@erste.uuid}.body')")
    assert_equal 0, KnowledgeItem.replies.where(parent_type: "KnowledgeItem", parent_uuid: @erste.uuid).count

    # Wieder öffnen: frisches, leeres Feld.
    erste.find("[data-ui-icon='nebenfrage_stellen']", match: :first).click
    within(erste) do
      feld = find("#nebenfaden_inhalt_#{@erste.uuid} .cm-content", wait: 10)
      assert_equal "", feld.text.strip
    end
  end

  # #2278 (Hans, 10.11.): „STRG+UMSCHALT+ENTER funktioniert nicht mehr." Mit
  # einem offenen Nebenfaden stehen mehrere Antwortfelder in der Card; der
  # Shortcut griff blind das erste (das leere im Nebenfaden) und tat nichts.
  def warte_bis
    Timeout.timeout(10) { sleep 0.1 until yield }
    true
  rescue Timeout::Error
    false
  end

  test "Strg+Umschalt+Enter sendet aus dem Hauptfeld, auch wenn ein Nebenfaden offen ist" do
    visit "/tasks?stack=task:#{@task.id}"
    karte(@erste).find("[data-ui-icon='nebenfrage_stellen']", match: :first).click
    assert_selector "#nebenfaden_inhalt_#{@erste.uuid} .cm-content", wait: 10
    haupt = find("form[data-reply-compose][data-controller~='reply-timer'] .cm-content", wait: 10)
    haupt.send_keys("Hauptstrom per Tastatur")
    haupt.send_keys([:control, :shift, :enter])
    assert warte_bis { @task.replies.count == 3 }, "Antwort im Hauptstrom gesendet"
  end

  test "Strg+Umschalt+Enter sendet aus dem Feld im Nebenfaden" do
    visit "/tasks?stack=task:#{@task.id}"
    karte(@erste).find("[data-ui-icon='nebenfrage_stellen']", match: :first).click
    feld = find("#nebenfaden_inhalt_#{@erste.uuid} .cm-content", wait: 10)
    feld.send_keys("Nebenfrage per Tastatur")
    feld.send_keys([:control, :shift, :enter])
    assert warte_bis { KnowledgeItem.replies.where(parent_type: "KnowledgeItem", parent_uuid: @erste.uuid).where.not(published_at: nil).exists? },
           "Antwort im Nebenfaden gesendet"
  end
end
