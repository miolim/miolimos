require "test_helper"

# #2066 (Hans): „Bei den Antworten zu Beginn der Zeile mit dem Datum und der
# Anzahl der Wörter bitte die Nummer der Antwort anzeigen zusammen mit der
# Gesamtanzahl, also für die vierte von acht Antworten: (4/8). So kann man
# sich besser orientieren, wo im Thread man sich gerade befindet."
#
# Der Punkt, an dem das schiefgehen kann: Die Liste zeigt nur die letzten
# ZWEI Antworten offen und klappt die älteren weg. Würde je Ausschnitt
# gezählt, stünde unter der neuesten „(2/2)" — die Nummer sagte dann das
# Gegenteil dessen, wozu sie da ist.
class AntwortNummern2066Test < ActionDispatch::IntegrationTest
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2066-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    %w[Topic Task Actor KnowledgeItem].each { |r| grant(@hans, r, %w[read create update delete]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @task = Task.create!(title: "Verlauf", creator: @hans, assignee: @hans, status: "open")
  end

  def antwort(text, minuten_her)
    ki = KnowledgeItem.create!(
      uuid: SecureRandom.uuid, title: text, item_type: :reply,
      creator: @hans, parent_type: "Task", parent_id_int: @task.id,
      file_path: "knowledge/replies/#{SecureRandom.hex(4)}.md",
      content_hash: "h", body: text, published_at: minuten_her.minutes.ago
    )
    ki.update_columns(created_at: minuten_her.minutes.ago)
    ki
  end

  # Reihenfolge wie in der Anzeige: älteste zuerst.
  def nummern_im_html(body)
    body.scan(/\((\d+)\/(\d+)\)/).map { |a, b| "#{a}/#{b}" }
  end

  test "acht Antworten werden 1 bis 8 durchnummeriert" do
    8.downto(1) { |i| antwort("Antwort #{9 - i}", i * 10) }
    get "/tasks/#{@task.id}/replies"
    assert_response :ok
    assert_equal %w[1/8 2/8 3/8 4/8 5/8 6/8 7/8 8/8], nummern_im_html(@response.body),
                 "die Nummern müssen im ganzen Verlauf zählen, nicht je Ausschnitt"
  end

  # Die eigentliche Falle: ältere weggeklappt, letzte zwei offen.
  test "die weggeklappten Aelteren zaehlen mit" do
    3.downto(1) { |i| antwort("A#{4 - i}", i * 10) }
    get "/tasks/#{@task.id}/replies"
    # Die beiden letzten sind 2 und 3 — nicht 1 und 2.
    assert_equal %w[1/3 2/3 3/3], nummern_im_html(@response.body)
  end

  test "eine einzelne Antwort steht als 1 von 1" do
    antwort("Allein", 5)
    get "/tasks/#{@task.id}/replies"
    assert_equal %w[1/1], nummern_im_html(@response.body)
  end

  test "ohne Antworten steht keine Nummer da" do
    get "/tasks/#{@task.id}/replies"
    assert_empty nummern_im_html(@response.body)
  end

  test "die Nummer steht vor Datum und Wortzahl" do
    antwort("Ein Text mit fünf Wörtern", 5)
    get "/tasks/#{@task.id}/replies"
    zeile = @response.body[/\(1\/1\).{0,400}/m]
    assert zeile, "Nummer nicht gefunden"
    assert_match(/\d{2}\.\d{2}\.\d{4}/, zeile, "Datum muss nach der Nummer kommen")
    assert_includes zeile, "Wörter", "Wortzahl muss nach der Nummer kommen"
  end
end
