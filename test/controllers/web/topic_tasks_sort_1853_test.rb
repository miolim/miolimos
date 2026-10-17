require "test_helper"

# #1853 (Hans): Vier Meldungen am Aufgaben-Reiter der Thema-Card. Drei davon
# hängen an derselben Kette: Der Reiter trägt seinen Zustand ausschließlich in
# der Adresse — wird die neu gebaut statt ergänzt, ist der Zustand weg.
class TopicTasksSort1853Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-1853-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @topic = create_topic(creator: @hans, name: "Sortierthema")
    # Absichtlich gegen die manuelle Reihenfolge: Position 1 ist alphabetisch
    # die letzte.
    @zebra = Task.create!(title: "Zebra", creator: @hans, status: "open")
    @alpha = Task.create!(title: "Alpha", creator: @hans, status: "open")
    TaskTopic.create!(task: @zebra, topic: @topic, position: 1)
    TaskTopic.create!(task: @alpha, topic: @topic, position: 2)
  end

  def reihenfolge(body)
    body.scan(/task_row_(\d+)/).flatten.map(&:to_i).uniq
  end

  # Der eigentliche Fund: @sort/@dir setzte nur TopicsController#show, aber
  # JEDER Reiter- und Toggle-Klick geht über #list_card. Dort blieb die
  # Sortierung wirkungslos — und das Menü konnte nichts markieren, weil
  # current_sort immer nil war.
  test "list_card sortiert wirklich nach dem sort-Parameter" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "title" }
    assert_response :ok
    assert_equal [ @alpha.id, @zebra.id ], reihenfolge(@response.body),
                 "nach Titel aufsteigend muss Alpha vor Zebra stehen"
  end

  test "list_card beachtet auch die Richtung" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "title", dir: "desc" }
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body)
  end

  test "ohne sort-Parameter gilt weiter die manuelle Reihenfolge" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks" }
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body),
                 "Position 1 zuerst"
  end

  # Hans: „beim erneuten Aufruf des Sortier-Menües wird nicht angezeigt,
  # wonach gerade sortiert wird und in welcher Richtung."
  test "das Menue markiert die gewaehlte Sortierung und Richtung" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "title", dir: "desc" }
    knopf = @response.body[/<button[^>]*name="sort"[^>]*value="title"[^>]*>/]
    assert knopf, "Sortier-Knopf für Titel nicht gefunden"
    assert_includes knopf, 'aria-pressed="true"'

    richtung = @response.body[/<button[^>]*name="dir"[^>]*value="desc"[^>]*>/]
    assert_includes richtung, 'aria-pressed="true"'
    auf = @response.body[/<button[^>]*name="dir"[^>]*value="asc"[^>]*>/]
    assert_includes auf, 'aria-pressed="false"'
  end

  # Hans: „auch den default."
  test "ohne Auswahl ist die Voreinstellung markiert" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks" }
    manuell = @response.body[/<button[^>]*name="sort"[^>]*value="manual"[^>]*>/]
    assert_includes manuell, 'aria-pressed="true"', "Manuell ist die Voreinstellung"
    titel = @response.body[/<button[^>]*name="sort"[^>]*value="title"[^>]*>/]
    assert_includes titel, 'aria-pressed="false"'
  end

  # Der Server sortiert ohne Angabe aufsteigend; die Leiste nahm „desc" an.
  test "ohne Richtungsangabe ist aufsteigend markiert" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks" }
    auf = @response.body[/<button[^>]*name="dir"[^>]*value="asc"[^>]*>/]
    assert_includes auf, 'aria-pressed="true"'
  end

  # Hans: „Wenn man aus dem Menü unter dem Sortier-Button einen Eintrag
  # auswählt, werden alle Toggle zurückgesetzt."
  test "das Sortier-Menue traegt Zuweisung und Status als Hidden-Felder mit" do
    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", task_status: "all", assignee_id: "all" }
    assert_response :ok
    assert_match(/<input[^>]*type="hidden"[^>]*name="task_status"[^>]*value="all"/, @response.body)
    assert_match(/<input[^>]*type="hidden"[^>]*name="assignee_id"[^>]*value="all"/, @response.body)
  end

  # Und umgekehrt: Sortierung und Richtung sind kombinierbar. Vorher schickte
  # jeder Knopf nur seinen eigenen Namen, der andere Wert fiel auf die
  # Vorgabe zurück.
  test "das Sortier-Menue traegt die laufende Sortierung mit" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "title", dir: "desc" }
    assert_match(/<input[^>]*type="hidden"[^>]*name="sort"[^>]*value="title"/, @response.body)
    assert_match(/<input[^>]*type="hidden"[^>]*name="dir"[^>]*value="desc"/, @response.body)
  end

  # Die Durchreiche-Felder zaehlen nicht als Filter — sonst traegt das
  # Filter-Symbol dauerhaft ein Zahlenzeichen, obwohl nichts gefiltert ist.
  test "Zuweisung und Status zaehlen nicht in das Filter-Zeichen" do
    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", task_status: "all", assignee_id: "all" }
    assert_no_match(/bg-emerald-600[^>]*>\s*[12]\s*</, @response.body,
                    "kein Filter gesetzt, also kein Zähler am Filter-Symbol")
  end

  test "ein echter Filter zaehlt weiterhin" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", priority: "high" }
    assert_match(/bg-emerald-600/, @response.body)
  end

  # Der Zuruecksetzen-Link baute die Query per String-Anhang — bei einem Pfad,
  # der schon eine Query hat, ergab das ein zweites Fragezeichen.
  test "der Zuruecksetzen-Link hat genau ein Fragezeichen" do
    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", sort: "title", priority: "high", task_status: "all" }
    links = @response.body.scan(/href="([^"]*list_card[^"]*)"/).flatten
    # #1853 Punkt 1: Der Link trägt die Filternamen jetzt ausdrücklich LEER —
    # seit eine gemerkte Einstellung einspringt, wo ein Parameter fehlt, wäre
    # Weglassen die Aussage „nimm den alten Filter wieder".
    reset = links.find { |l| l.include?("sort=title") && l.include?("priority=&amp;") }
    assert reset, "Zurücksetzen-Link nicht gefunden in #{links.inspect}"
    assert_equal 1, reset.count("?"), "genau ein Fragezeichen: #{reset}"
    assert_includes reset, "task_status=all", "der Status muss das Zurücksetzen überleben"
    assert_includes reset, "tag=", "auch der zweite Filter wird ausdrücklich geleert"
  end

  # #1934 (Hans): „Darüber hinaus sollte es eine Sortierung nach ‚Letzter
  # Antwort' geben." Der Reiter ist die Stelle, die er genannt hat — hier läuft
  # sie über TopicListUpdating, nicht über TaskQuery.
  test "#1934: der Reiter sortiert nach der letzten Antwort" do
    antwort = lambda do |task, zeit|
      KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "R-#{SecureRandom.hex(2)}",
                            item_type: :reply, creator: @hans, file_path: "x/#{SecureRandom.hex(3)}.md",
                            content_hash: "h", body: "Beitrag", parent_type: "Task",
                            parent_id_int: task.id, published_at: zeit, created_at: zeit)
    end
    # Zebra steht manuell vorn, hat aber die AELTERE Antwort.
    antwort.call(@zebra, 3.days.ago)
    antwort.call(@alpha, 1.hour.ago)

    # Ohne Richtung: neueste Antwort oben — alles andere wäre hier sinnlos.
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "last_reply" }
    assert_response :ok
    assert_equal [ @alpha.id, @zebra.id ], reihenfolge(@response.body),
                 "ohne dir-Parameter gilt absteigend"

    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "last_reply", dir: "asc" }
    assert_equal [ @zebra.id, @alpha.id ], reihenfolge(@response.body)
  end

  test "#1934: die Sortierung steht im Menue des Reiters" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks" }
    assert_includes @response.body, I18n.t("tasks.sort_last_reply")
    assert_match(/name="sort"[^>]*value="last_reply"/, @response.body)
  end

  # #1946 (Hans): „Wenn man die Sortierung nach Geändert wählt und dann die
  # Sortierreihenfolge umkehrt — passiert nichts."
  #
  # Gemessen: Die OFFENE Liste reagierte sehr wohl. Die ERLEDIGTE nicht — sie
  # stand fest auf completed_at DESC und ignorierte Sortierung UND Richtung.
  # In Hans' Thema sind 612 Aufgaben erledigt; dort passierte wirklich nichts.
  test "#1946: auch die erledigten Aufgaben folgen der gewaehlten Sortierung" do
    alt = Task.create!(title: "Frueh erledigt", creator: @hans, status: "done",
                       completed_at: 1.day.ago)
    neu = Task.create!(title: "Spaet erledigt", creator: @hans, status: "done",
                       completed_at: 1.hour.ago)
    TaskTopic.create!(task: alt, topic: @topic, position: 3)
    TaskTopic.create!(task: neu, topic: @topic, position: 4)
    # Geaendert-Zeitpunkte GEGEN die Erledigt-Reihenfolge setzen, damit sich
    # die beiden Sortierungen unterscheiden muessen.
    alt.update_columns(updated_at: 1.hour.ago)
    neu.update_columns(updated_at: 1.day.ago)

    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", task_status: "done", sort: "updated_at", dir: "desc" }
    assert_response :ok
    assert_equal [ alt.id, neu.id ], reihenfolge(@response.body),
                 "absteigend nach Geaendert: die zuletzt geaenderte zuerst"

    get "/topics/#{@topic.slug}/list_card",
        params: { tab: "tasks", task_status: "done", sort: "updated_at", dir: "asc" }
    assert_equal [ neu.id, alt.id ], reihenfolge(@response.body),
                 "die Richtung muss auch hier umschalten"
  end

  test "#1946: ohne gewaehlte Sortierung bleibt zuletzt erledigt zuerst" do
    alt = Task.create!(title: "Frueh erledigt", creator: @hans, status: "done",
                       completed_at: 1.day.ago)
    neu = Task.create!(title: "Spaet erledigt", creator: @hans, status: "done",
                       completed_at: 1.hour.ago)
    TaskTopic.create!(task: alt, topic: @topic, position: 3)
    TaskTopic.create!(task: neu, topic: @topic, position: 4)

    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", task_status: "done" }
    assert_equal [ neu.id, alt.id ], reihenfolge(@response.body),
                 "die Vorgabe der Erledigt-Liste bleibt completed_at absteigend"
  end
end
