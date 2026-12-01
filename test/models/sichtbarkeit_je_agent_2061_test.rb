require "test_helper"

# #2061 (Hans): „Ich würde trotzdem norm_builder und norm_tester nicht
# gegenseitig die Aufgaben anschauen lassen. Kannst Du das einbauen, dass man
# das für die Agenten steuern kann?"
#
# Gemessen vor dem Bauen: Jeder der acht Agenten sah alle 1.821 Aufgaben und
# alle 43 Themen (ein menschliches Mitglied ohne Mitgliedschaft: 0 von 43).
# Das ist die Ausnahme aus #602 — seit #2061 je Agent abschaltbar.
#
# Diese Tests sind der eigentliche Gegenstand der Änderung: Eine
# Sichtbarkeitsregel, die niemand prüft, ist eine Behauptung.
class SichtbarkeitJeAgent2061Test < ActiveSupport::TestCase
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-2061-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret", role: :admin)
    @bauer  = AgentActor.create!(name: "bauer-#{SecureRandom.hex(3)}", description: "pflegt",
                                 email: "b-#{SecureRandom.hex(3)}@t.local", active: true)
    @pruefer = AgentActor.create!(name: "pruefer-#{SecureRandom.hex(3)}", description: "misst",
                                  email: "p-#{SecureRandom.hex(3)}@t.local", active: true)

    @werk  = Topic.create!(name: "Werk",  slug: "werk-#{SecureRandom.hex(3)}",  creator: @hans)
    @pruef = Topic.create!(name: "Pruef", slug: "pruef-#{SecureRandom.hex(3)}", creator: @hans)
    @werk_aufgabe  = aufgabe("Annotation ergaenzen", @werk)
    @pruef_aufgabe = aufgabe("Fall 7 messen",        @pruef)
  end

  def aufgabe(titel, topic, assignee: @hans)
    # #2613: veröffentlicht — ein Entwurf (Vorgabe bei Agenten) gehört nur Hans.
    t = Task.create!(title: titel, creator: @hans, assignee: assignee, status: :open, published_at: Time.current)
    TaskTopic.create!(task: t, topic: topic)
    t
  end

  test "ohne Schalter bleibt alles, wie es war" do
    assert @bauer.visibility_exempt?
    assert_includes Task.visible_to(@bauer), @pruef_aufgabe
    assert_includes Topic.visible_to(@bauer), @pruef
  end

  test "mit Schalter faellt der Agent unter die Mitglieds-Regel" do
    @bauer.update!(visibility_restricted: true)
    assert_not @bauer.visibility_exempt?
    assert_not_includes Task.visible_to(@bauer), @pruef_aufgabe, "fremdes Thema bleibt fremd"
    assert_not_includes Topic.visible_to(@bauer), @pruef
  end

  # Der Punkt der ganzen Übung: Zwei Agenten sehen einander nicht mehr.
  test "zwei beschraenkte Agenten sehen die Aufgaben des anderen nicht" do
    @bauer.update!(visibility_restricted: true)
    @pruefer.update!(visibility_restricted: true)
    TopicMembership.create!(topic: @werk,  actor: @bauer,   role: :editor)
    TopicMembership.create!(topic: @pruef, actor: @pruefer, role: :editor)

    assert_includes     Task.visible_to(@bauer), @werk_aufgabe
    assert_not_includes Task.visible_to(@bauer), @pruef_aufgabe
    assert_includes     Task.visible_to(@pruefer), @pruef_aufgabe
    assert_not_includes Task.visible_to(@pruefer), @werk_aufgabe
  end

  # Ohne Mitgliedschaft bliebe ein beschränkter Agent auf dem Trockenen —
  # außer bei dem, was ihm persönlich zugewiesen ist. Das ist die Falle beim
  # Einschalten, deshalb steht sie als Test da.
  test "zugewiesene Aufgaben bleiben auch ohne Mitgliedschaft sichtbar" do
    eigene = aufgabe("Mir zugewiesen", @pruef, assignee: @bauer)
    @bauer.update!(visibility_restricted: true)
    assert_includes     Task.visible_to(@bauer), eigene
    assert_not_includes Task.visible_to(@bauer), @pruef_aufgabe
  end

  # Schreiben hängt an derselben Frage — ein beschränkter Agent darf in
  # fremden Themen nichts mehr ändern.
  test "der Schalter wirkt auch aufs Schreiben" do
    assert @pruef_aufgabe.writable_by?(@bauer)
    @bauer.update!(visibility_restricted: true)
    assert_not @pruef_aufgabe.writable_by?(@bauer)
    TopicMembership.create!(topic: @werk, actor: @bauer, role: :editor)
    assert @werk_aufgabe.writable_by?(@bauer), "im eigenen Thema als Bearbeiter schon"
  end

  # Ein Admin darf sich nicht aussperren lassen: Er muss den Schalter wieder
  # lösen können, auch wenn ihn jemand an einem Menschen gesetzt hat.
  test "bei einem Menschen aendert der Schalter nichts" do
    @hans.update!(visibility_restricted: true)
    assert @hans.visibility_exempt?, "Admins bleiben ausgenommen"
  end

  test "Wissenseintraege folgen derselben Regel" do
    ki = KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Fallsammlung",
                               item_type: :note, creator: @hans,
                               file_path: "knowledge/notes/#{SecureRandom.hex(4)}.md",
                               content_hash: "h", body: "geheim")
    KnowledgeItemTopic.create!(knowledge_item_uuid: ki.uuid, topic: @pruef)
    assert_includes KnowledgeItem.visible_to(@bauer), ki
    @bauer.update!(visibility_restricted: true)
    assert_not_includes KnowledgeItem.visible_to(@bauer), ki
  end
end
