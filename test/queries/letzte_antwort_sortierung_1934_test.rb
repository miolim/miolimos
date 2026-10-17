require "test_helper"

# #1934 (Hans): „Beim Topic auf dem Reiter Aufgaben kann die Sortierung nach
# ‚Geändert' erfolgen. Das scheint nur eine Änderung der Aufgabe selbst oder der
# Meta-Daten zu erfassen. Darüber hinaus sollte es eine Sortierung nach
# ‚Letzter Antwort' geben."
#
# Vorab auf Produktion nachgemessen: Bei 59 von 1.555 Aufgaben mit Antworten ist
# die letzte Antwort NEUER als `tasks.updated_at` — eine Antwort fasst die
# Aufgabe also nicht an, Hans' Beobachtung stimmt.
class LetzteAntwortSortierung1934Test < ActiveSupport::TestCase
  setup do
    @hans = create_human(email: "la-#{SecureRandom.hex(3)}@t.local")
    @alt    = aufgabe("alte Antwort")
    @neu    = aufgabe("neue Antwort")
    @stumm  = aufgabe("ohne Antwort")

    antwort(@alt, 5.days.ago)
    antwort(@neu, 1.hour.ago)
    # Die Aufgabe selbst wurde SPAETER angefasst als ihre Antwort — genau der
    # Fall, in dem „Geändert" und „Letzte Antwort" auseinanderlaufen.
    @alt.update_columns(updated_at: Time.current)
  end

  def aufgabe(titel)
    Task.create!(title: titel, creator: @hans, assignee: @hans, status: :open)
  end

  def antwort(task, zeit, veroeffentlicht: true)
    KnowledgeItem.create!(uuid: SecureRandom.uuid, title: "Reply-#{SecureRandom.hex(2)}",
                          item_type: :reply, creator: @hans,
                          file_path: "x/#{SecureRandom.hex(3)}.md", content_hash: "h",
                          body: "Beitrag", parent_type: "Task", parent_id_int: task.id,
                          published_at: (veroeffentlicht ? zeit : nil), created_at: zeit)
  end

  def reihenfolge(sort:, dir: nil)
    TaskQuery.new({ sort: sort, dir: dir }.compact, actor: @hans).relation.pluck(:id)
  end

  test "#1934: nach letzter Antwort sortiert, neueste oben" do
    ids = reihenfolge(sort: "last_reply")
    assert_equal [ @neu.id, @alt.id ], ids.first(2)
    assert_equal @stumm.id, ids.last, "ohne Antwort gehoert ans Ende"
  end

  test "#1934: aufsteigend dreht die Reihenfolge, Stumme bleiben hinten" do
    ids = reihenfolge(sort: "last_reply", dir: "asc")
    assert_equal [ @alt.id, @neu.id ], ids.first(2)
    assert_equal @stumm.id, ids.last, "NULLS LAST gilt in BEIDE Richtungen"
  end

  # Der Unterschied, um den Hans gebeten hat: „Geändert" und „Letzte Antwort"
  # muessen auseinanderlaufen koennen.
  test "#1934: Geaendert und Letzte Antwort sind nicht dasselbe" do
    nach_aenderung = reihenfolge(sort: "updated_at")
    nach_antwort   = reihenfolge(sort: "last_reply")
    assert_equal @alt.id, nach_aenderung.first, "die zuletzt angefasste Aufgabe"
    assert_equal @neu.id, nach_antwort.first,   "die zuletzt beantwortete Aufgabe"
    assert_not_equal nach_aenderung.first, nach_antwort.first
  end

  # Ein Entwurf ist noch nicht im Gespraech — dieselbe Grenze wie in
  # KnowledgeItem.replies_for.
  test "#1934: ein unveroeffentlichter Entwurf zaehlt nicht als Antwort" do
    entwurf = aufgabe("nur Entwurf")
    antwort(entwurf, Time.current, veroeffentlicht: false)

    ids = reihenfolge(sort: "last_reply")
    # Waere der Entwurf gezaehlt worden, stuende die Aufgabe mit ihrer
    # taufrischen „Antwort" ganz vorn. Sie gehoert zu den Stummen ans Ende.
    assert_equal @neu.id, ids.first, "der Entwurf darf die Spitze nicht uebernehmen"
    assert_equal [ @stumm.id, entwurf.id ].sort, ids.last(2).sort,
                 "Aufgaben ohne VEROEFFENTLICHTE Antwort stehen hinten"
  end

  # #563-Fehlerklasse: Zwei Stellen sortieren Aufgaben — TaskQuery (Hauptliste)
  # und der Themen-Reiter. Beide muessen denselben Ausdruck benutzen, sonst
  # sortiert derselbe Knopf an zwei Orten verschieden.
  #
  # #1853: Die Reiter-Sortierung steht jetzt in TopicTasksState (vorher in
  # TopicListLoading) — sie wird dort auch vom Stapel-Restore-Pfad gebraucht,
  # der ohne Controller rendert. Der Waechter zieht mit; dass er beim Umzug
  # angeschlagen hat, ist genau sein Zweck.
  test "#1934: beide Sortierstellen nutzen denselben Ausdruck" do
    quellen = %w[app/queries/task_query.rb app/queries/topic_tasks_state.rb]
                .to_h { |pfad| [pfad, File.read(Rails.root.join(pfad))] }
    quellen.each do |pfad, inhalt|
      assert_match(/when "last_reply"/, inhalt, "#{pfad} kennt die Sortierung nicht")
      assert_match(/Task\.letzte_antwort_sql/, inhalt,
                   "#{pfad} baut den Ausdruck selbst statt ihn aus Task zu nehmen")
    end
  end

  test "#1934: der Ausdruck zaehlt nur veroeffentlichte Antworten dieser Aufgabe" do
    assert_match(/item_type = #{KnowledgeItem.item_types.fetch("reply")}/, Task.letzte_antwort_sql)
    assert_match(/parent_id_int = tasks.id/, Task.letzte_antwort_sql)
    assert_match(/published_at IS NOT NULL/, Task.letzte_antwort_sql)
  end
end
