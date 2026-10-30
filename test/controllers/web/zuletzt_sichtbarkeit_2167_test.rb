require "test_helper"

# #2167 (gemeldet von immoos_builder aus #2164; der Fehler steckt im Code von
# #1974): Die Zuletzt-Leiste und der Verlauf haben die Sichtbarkeit aus #602
# nicht geprüft.
#
# Das Schadensszenario, wörtlich aus seiner Meldung: „Vorher holte ein
# Mitglied per POST /actor_views mit fremder Kennung den Titel jeder privaten
# Aufgabe in seine Leiste." Der Stempel-Endpunkt prüfte nur die ART und dass
# die Kennung nicht leer ist — und weil dort der CSRF-Schutz ausgesetzt ist
# (sendBeacon), ging das ohne Token.
#
# Es gab an keiner der vier Stellen einen Sichtbarkeitstest. Deshalb hier
# einer je Stelle, jeweils mit einem ZWEITEN Mitglied:
#   1. der Stempel-Endpunkt (404, und es entsteht keine Zeile),
#   2. ZuletztGeoeffnet.zuletzt (Altstempel dürfen nichts durchlassen),
#   3. Topic.recently_opened_for — direkt UND über den Umweg Aufgabe→Thema,
#   4. die Verlaufs-Card.
#
# Alle Actors hier sind `member`. Mit einem Admin wäre der Test wertlos:
# `Actor#visibility_exempt?` lässt Admins durch, der Filter griffe nie.
class ZuletztSichtbarkeit2167Test < ActionDispatch::IntegrationTest
  setup do
    @ich     = mitglied("ich")
    @fremder = mitglied("fremd")

    # Das fremde Thema samt Inhalt — für mich unsichtbar, weil ich dort kein
    # Mitglied bin und nichts davon erstellt habe.
    @fremdes_thema = create_topic(creator: @fremder, name: "Fremdes Thema #{SecureRandom.hex(3)}")
    @fremde_aufgabe = Task.create!(title: "Geheime fremde Aufgabe", creator: @fremder, status: :open)
    TaskTopic.create!(task: @fremde_aufgabe, topic: @fremdes_thema, position: 1)

    @eigene_aufgabe = Task.create!(title: "Meine Aufgabe", creator: @ich, status: :open)

    anmelden(@ich)
  end

  def mitglied(name)
    a = HumanActor.create!(name: name, email: "#{name}-2167-#{SecureRandom.hex(3)}@t.local",
                           password: "secretsecret", role: :member)
    %w[Task Topic Actor KnowledgeItem Source Awaiting].each { |r| grant(a, r, %w[read create update]) }
    a
  end

  def anmelden(actor)
    post "/login", params: { email: actor.email, password: "secretsecret" }
  end

  def stempeln(typ, id)
    post "/actor_views", params: { viewable_type: typ, viewable_id: id.to_s, duration_ms: 1000 }
  end

  # --- 1. Der Stempel-Endpunkt ---

  test "eine fremde Aufgabe laesst sich nicht stempeln" do
    assert_no_difference -> { ActorView.count } do
      stempeln("Task", @fremde_aufgabe.id)
    end
    assert_response :not_found
  end

  # 404, nicht 403: Sonst verraet die Antwort, dass die Kennung existiert.
  test "eine Kennung, die es nicht gibt, antwortet wie eine fremde" do
    stempeln("Task", 999_999_999)
    assert_response :not_found
  end

  test "die eigene Aufgabe laesst sich weiter stempeln" do
    assert_difference -> { ActorView.count }, 1 do
      stempeln("Task", @eigene_aufgabe.id)
    end
    assert_response :success
  end

  # `Source` kennt die Sichtbarkeitsregel bewusst NICHT. Ein Filter, der das
  # nicht unterscheidet, bricht hier mit NoMethodError — genau deshalb gibt
  # es `Sichtbarkeit.filtern/sichtbar?`.
  test "eine Quelle laesst sich stempeln, obwohl sie keine Sichtbarkeitsregel hat" do
    quelle = Source.create!(title: "Eine Quelle", csl_type: "article-journal", creator: @ich)
    assert_difference -> { ActorView.count }, 1 do
      stempeln("Source", quelle.id)
    end
    assert_response :success
  end

  # --- 2. Die Liste loest Altstempel nicht auf ---

  # Stempel von VOR dieser Aufgabe liegen in der Datenbank und tragen Fremdes.
  # Der Endpunkt allein genuegt deshalb nicht.
  test "ein Altstempel auf eine fremde Aufgabe erscheint nicht in der Liste" do
    ActorView.create!(actor: @ich, viewable_type: "Task",
                      viewable_id: @fremde_aufgabe.id.to_s,
                      viewed_at: 5.minutes.ago, duration_ms: 1000)
    ActorView.create!(actor: @ich, viewable_type: "Task",
                      viewable_id: @eigene_aufgabe.id.to_s,
                      viewed_at: 1.minute.ago, duration_ms: 1000)

    titel = ZuletztGeoeffnet.eintraege(@ich, art: "task", anzahl: 10).map(&:title)
    assert_includes titel, @eigene_aufgabe.title
    assert_not_includes titel, @fremde_aufgabe.title,
                        "der Titel der fremden Aufgabe darf nicht aufgeloest werden"
  end

  # --- 3. Die Themen-Variante, beide Wege ---

  test "ein fremdes Thema erscheint nicht in der Themen-Leiste" do
    ActorView.create!(actor: @ich, viewable_type: "Topic",
                      viewable_id: @fremdes_thema.id.to_s,
                      viewed_at: 2.minutes.ago, duration_ms: 1000)
    assert_not_includes Topic.recently_opened_for(@ich, limit: 10), @fremdes_thema
  end

  # Der Umweg: Nicht das Thema wurde gestempelt, sondern eine Aufgabe darin.
  # Die Rechnung oben filtert die Aufgaben NICHT — der Filter am Ende muss
  # beides fangen.
  test "ein fremdes Thema kommt auch nicht ueber eine fremde Aufgabe herein" do
    ActorView.create!(actor: @ich, viewable_type: "Task",
                      viewable_id: @fremde_aufgabe.id.to_s,
                      viewed_at: 2.minutes.ago, duration_ms: 1000)
    assert_not_includes Topic.recently_opened_for(@ich, limit: 10), @fremdes_thema
  end

  test "ein eigenes Thema erscheint weiter" do
    mein_thema = create_topic(creator: @ich, name: "Mein Thema #{SecureRandom.hex(3)}")
    ActorView.create!(actor: @ich, viewable_type: "Topic",
                      viewable_id: mein_thema.id.to_s,
                      viewed_at: 1.minute.ago, duration_ms: 1000)
    assert_includes Topic.recently_opened_for(@ich, limit: 10), mein_thema
  end

  # --- 4. Die Verlaufs-Card ---

  test "der Verlauf zeigt den Titel einer fremden Aufgabe nicht" do
    ActorView.create!(actor: @ich, viewable_type: "Task",
                      viewable_id: @fremde_aufgabe.id.to_s,
                      viewed_at: 3.minutes.ago, duration_ms: 1000)
    ActorView.create!(actor: @ich, viewable_type: "Task",
                      viewable_id: @eigene_aufgabe.id.to_s,
                      viewed_at: 1.minute.ago, duration_ms: 1000)

    get "/history/list_card"
    assert_response :success
    assert_includes @response.body, @eigene_aufgabe.title
    assert_not_includes @response.body, @fremde_aufgabe.title
  end
end
