require "test_helper"
require_relative "../../support/doppellinien"

# #2843 (aus immoOS #1685 übernommen; Hans: „In der Regel sollen nicht zwei
# Linien unmittelbar aufeinander folgen.")
#
# Geprüft wird das GERENDERTE HTML der Cards (test/support/doppellinien.rb):
# Die zweite Linie kommt meist aus einem Partial, und manche Doppelung
# entsteht erst durch die Daten (ein Block dazwischen bleibt leer).
class Doppellinien1685Test < ActionDispatch::IntegrationTest
  setup do
    @hans = create_human(password: "secretsecret")
    %w[Task Topic KnowledgeItem Actor TimeEntry].each { |rt| grant(@hans, rt, %w[read create update]) }
    post "/login", params: { email: @hans.email, password: "secretsecret" }
    @topic = Topic.create!(name: "Linien", slug: "linien-#{SecureRandom.hex(3)}", creator: @hans)
    @task = Task.create!(title: "Linien-Aufgabe", description: "Text", creator: @hans, assignee: @hans)
    @leer = Task.create!(title: "Ohne alles", creator: @hans, assignee: @hans)
  end

  def linien(pfad)
    get pfad
    assert_response :success
    Doppellinien.in(@response.body)
  end

  test "der Prüfer selbst: zwei Linien ohne Inhalt dazwischen fallen auf, mit Inhalt nicht" do
    assert_equal 1, Doppellinien.in(%(<p>a</p><hr><div class="x"><hr class="zwei"></div><p>b</p>)).size
    assert_equal 1, Doppellinien.in(%(<hr><div class="hidden"><p>unsichtbar</p></div><div class="border-t pt-2">b</div>)).size
    assert_empty Doppellinien.in(%(<hr><p>Text</p><hr><input type="text"><hr>))
    assert_empty Doppellinien.in(%(<hr><input type="hidden" name="x"><p>Text</p><hr>))
  end

  test "Aufgaben-Card, mit und ohne Inhalt, trägt keine doppelten Linien" do
    assert_empty linien(card_task_path(@task))
    assert_empty linien(card_task_path(@leer))
  end

  test "Themen-Card und Themen-Listen tragen keine doppelten Linien" do
    assert_empty linien(card_topic_path(@topic.slug))
    assert_empty linien(list_card_topic_path(@topic.slug))
    # Die Hauptlisten (Aufgaben, Themen, Personen) tragen heute gar keine
    # Trennlinie — ein Test dort bewiese nichts, deshalb fehlen sie hier.
  end
end
