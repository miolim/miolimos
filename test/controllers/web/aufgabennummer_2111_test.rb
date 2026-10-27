require "test_helper"

# #2111 (Hans): Zwei Wuensche an der Aufgabenliste — nach Aufgabennummer
# sortieren koennen, und die Nummern in einer eigenen, rechts buendigen
# Spalte sehen.
#
# Getestet werden die drei Stellen, an denen das lautlos kaputtgehen kann:
#   1. Der Sort-Key muss in BEIDEN Listen wirken. TopicTasksState#sortiert
#      fuehrt eine eigene Liste der Keys; ein dort fehlender Key faellt in
#      `else scope` und wird STILL verworfen — Antwort 200, Reihenfolge
#      unveraendert, nichts zu sehen.
#   2. `id` muss qualifiziert sein. Die Relation zieht includes(:subtasks),
#      eine Unteraufgabe ist selbst eine Task mit eigener id-Spalte.
#   3. Die Nummer muss AUSSERHALB des `unless task.done?`-Blocks stehen,
#      sonst fehlt die Spalte bei jeder erledigten Zeile.
class Aufgabennummer2111Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "hans-2111-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }

    @topic = create_topic(creator: @hans, name: "Nummernthema")
    # Titel absichtlich gegen die Nummernfolge: alphabetisch kehrt sich um.
    @frueh = Task.create!(title: "Zebra", creator: @hans, status: "open")
    @spaet = Task.create!(title: "Alpha", creator: @hans, status: "open")
    TaskTopic.create!(task: @frueh, topic: @topic, position: 2)
    TaskTopic.create!(task: @spaet, topic: @topic, position: 1)
  end

  def reihenfolge(body)
    body.scan(/task_row_(\d+)/).flatten.map(&:to_i).uniq
  end

  # --- 1. Sortieren, Hauptliste ---

  test "TaskQuery kennt id als Sort-Key und sortiert in beide Richtungen" do
    asc  = TaskQuery.new({ sort: "id" }.with_indifferent_access, actor: @hans)
    desc = TaskQuery.new({ sort: "id", dir: "desc" }.with_indifferent_access, actor: @hans)

    assert_equal "id",  asc.sort
    assert_equal "asc", asc.dir, "Vorgabe-Richtung aufsteigend (gleich wie im Themenreiter)"

    gefunden_asc  = asc.relation.pluck(:id)  & [ @frueh.id, @spaet.id ]
    gefunden_desc = desc.relation.pluck(:id) & [ @frueh.id, @spaet.id ]
    assert_equal [ @frueh.id, @spaet.id ], gefunden_asc
    assert_equal [ @spaet.id, @frueh.id ], gefunden_desc
  end

  # Der Grund fuer die Qualifizierung: ohne `tasks.` wirft Postgres bei
  # includes(:subtasks) einen ambiguous-column-Fehler statt zu sortieren.
  test "id-Sortierung bleibt mit Unteraufgaben in der Relation fehlerfrei" do
    Task.create!(title: "Unteraufgabe", creator: @hans, status: "open", parent: @frueh)
    q = TaskQuery.new({ sort: "id", task_status: "all" }.with_indifferent_access, actor: @hans)
    assert_nothing_raised { q.relation.pluck(:id) }
  end

  # --- 2. Sortieren, Aufgaben-Reiter des Themas ---

  test "der Aufgaben-Reiter sortiert ebenfalls nach Nummer" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "id" }
    assert_response :ok
    assert_equal [ @frueh.id, @spaet.id ], reihenfolge(@response.body),
                 "aufsteigend: die kleinere Nummer zuerst"

    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "id", dir: "desc" }
    assert_equal [ @spaet.id, @frueh.id ], reihenfolge(@response.body)
  end

  # Gegenprobe zur stillen Verwerfung: ohne den Key stand hier die manuelle
  # Reihenfolge (position 1 zuerst), also @spaet vor @frueh. Weicht die
  # Nummern-Sortierung davon ab, hat sie gegriffen.
  test "die Nummern-Sortierung weicht von der manuellen Reihenfolge ab" do
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks" }
    manuell = reihenfolge(@response.body)
    get "/topics/#{@topic.slug}/list_card", params: { tab: "tasks", sort: "id" }
    assert_not_equal manuell, reihenfolge(@response.body),
                     "sonst ist der Key in TopicTasksState#sortiert nicht angekommen"
  end

  # --- 3. Das Sortiermenue bietet die Dimension an ---

  test "das Sortiermenue der Hauptliste zeigt den Knopf Nummer" do
    get "/tasks/list_card"
    assert_response :ok
    assert_match(/name="sort"[^>]*value="id"/, @response.body)
    assert_includes @response.body, I18n.t("tasks.sort_number")
  end

  test "die Beschriftung gibt es auf deutsch und englisch" do
    assert_equal "Nummer", I18n.t("tasks.sort_number", locale: :de)
    assert_equal "Number", I18n.t("tasks.sort_number", locale: :en)
  end

  # --- 4. Die eigene Spalte ---

  # Buendig heisst: fixe Breite, rechte Kante als Bezug, gleiche
  # Ziffernbreite. Fehlt eines davon, wandert die Spalte wieder.
  # R1 (Hans): „moeglichst eng halten, also fuenfstellige Nummer plus das #"
  # — w-12 sind 48 px, die im Browser GEMESSENE Mindestbreite dafuer. Mein
  # erster Versuch `w-[6ch]` war zu eng (45,8 px): das # ist breiter als
  # eine Ziffer.
  test "die Nummer steht in einer eigenen Spalte mit fixer Breite" do
    get "/tasks/list_card"
    spalte = @response.body[/<span class="shrink-0 w-12 text-right[^"]*"[^>]*>#\d+<\/span>/]
    assert spalte, "eigene Nummern-Spalte nicht gefunden"
    assert_includes spalte, "tabular-nums"
    assert_includes spalte, "text-right"
  end

  # R1 (Hans): „ganz rechts soll weiter die Icon-Spalte stehen und links
  # daneben die Spalte mit den Aufgabennummern." Im Markup steht die Nummer
  # NACH der Wann-Skala (sie muss ausserhalb des done-Zweigs bleiben), also
  # macht erst order-last auf der Skala die gewuenschte Reihenfolge.
  test "die Wann-Skala steht optisch rechts von der Nummer" do
    get "/tasks/list_card"
    zeile = @response.body[/id="task_row_#{@spaet.id}".*?<\/li>/m]
    assert zeile, "Zeile nicht gefunden"

    skala = zeile[/<span data-controller="commitment-collapse"[^>]*>/]
    assert skala, "Wann-Skala nicht gefunden"
    assert_includes skala, "order-last",
                    "ohne order-last stuende die Nummer rechts von den Icons"

    # Die Reihenfolge im Markup ist die umgekehrte — genau deshalb braucht es
    # order-last. Faellt diese Zusicherung, ist die Nummer in den done-Zweig
    # gewandert und fehlt bei erledigten Zeilen.
    assert zeile.index("commitment-collapse") < zeile.index("w-12"),
           "die Nummer muss im Markup NACH der Skala stehen (ausserhalb von unless done?)"
  end

  # Der Fehler, der beim Bauen naheliegt: die Spalte in den rechten Block
  # legen, der unter `unless task.done?` steht.
  test "auch eine erledigte Aufgabe behaelt ihre Nummernspalte" do
    @frueh.update!(status: "done")
    get "/tasks/list_card", params: { task_status: "all" }
    assert_response :ok
    zeile = @response.body[/id="task_row_#{@frueh.id}".*?<\/li>/m]
    assert zeile, "Zeile der erledigten Aufgabe nicht gefunden"
    assert_match(/w-12 text-right[^"]*"[^>]*>##{@frueh.id}</, zeile,
                 "die Nummernspalte fehlt bei erledigten Aufgaben")
  end

  # R1: Erledigte Zeilen haben keine Wann-Skala. Ohne Ersatz sassen ihre
  # Nummern auf Prod gemessen 94 px weiter rechts als die der offenen — und
  # zwar in allen vier Sektionen, weil die nach Zusage gruppieren und nicht
  # nach Status. Die Blindspalte traegt denselben Controller und dieselben
  # inactive-Ziele, damit sie beim Einklappen mitgeht.
  test "eine erledigte Zeile bekommt eine Blindspalte statt der Wann-Skala" do
    @frueh.update!(status: "done")
    get "/tasks/list_card", params: { task_status: "all" }
    zeile = @response.body[/id="task_row_#{@frueh.id}".*?<\/li>/m]
    assert zeile, "Zeile der erledigten Aufgabe nicht gefunden"

    blind = zeile[/<span data-controller="commitment-collapse"[^>]*>/]
    assert blind, "Blindspalte fehlt — die Nummern waeren in gemischten Listen versetzt"
    assert_includes blind, "order-last"
    assert_includes blind, "aria-hidden"

    # Dieselbe Zahl Kaestchen wie die echte Skala Icons hat, sonst stimmt
    # die Breite nicht; drei davon klappen mit.
    assert_equal CommitmentsHelper::COMMITMENTS.size, zeile.scan(/class="p-0\.5 inline-flex"/).size
    assert_equal 3, zeile.scan(/data-commitment-collapse-target="inactive"/).size

    # Und keine Knoepfe/Formulare IN DER BLINDSPALTE — die Zeile selbst hat
    # weiter das Erledigt-Formular der Checkbox, das gehoert dazu.
    inhalt = zeile[/<span data-controller="commitment-collapse".*?<\/span>\s*<span class="shrink-0 w-12/m]
    assert inhalt, "Blindspalte nicht abgrenzbar"
    assert_no_match(/set_commitment|<form|<button/, inhalt,
                    "die Blindspalte darf keine Formulare oder Knoepfe mitbringen")
    assert_no_match(/<svg/, inhalt, "und kein Icon — sie ist nur Platzhalter")
  end

  # Gegenstueck: eine OFFENE Zeile hat die echte Skala, keine Blindspalte.
  test "eine offene Zeile hat die echte Wann-Skala mit Formularen" do
    get "/tasks/list_card"
    zeile = @response.body[/id="task_row_#{@spaet.id}".*?<\/li>/m]
    assert_match(/data-commitment-collapse-target="inactive"/, zeile)
    assert_match(/set_commitment/, zeile, "offene Zeilen brauchen die klickbare Skala")
    assert_no_match(/aria-hidden="true"\s*\n?\s*class="order-last/, zeile)
  end

  # Vorher sass die Nummer IM Titel-Link — dadurch hing ihre x-Position an
  # der Titellaenge. Steht sie dort wieder, ist die Spalte hinueber.
  test "die Nummer steht nicht mehr im Titel-Link" do
    get "/tasks/list_card"
    titel_links = @response.body.scan(/<a [^>]*data-controller="blade-link".*?<\/a>/m)
    assert titel_links.any?, "keine Titel-Links gefunden"
    titel_links.each do |a|
      assert_no_match(/tabular-nums/, a,
                      "die Nummer gehoert aus dem Titel-Link heraus")
    end
  end
end
