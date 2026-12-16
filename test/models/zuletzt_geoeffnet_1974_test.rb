require "test_helper"

# #1974 (Hans): „Vielleicht kann man die Funktion so verallgemeinern, dass man
# eine oder mehrere dieser Zuletzt-geöffnet Listen erzeugen kann (mit jeweils
# der Angabe, wie lang die Liste sein soll) und jeweils auswählen kann, welche
# Entität in der Liste angezeigt werden soll?"
class ZuletztGeoeffnet1974Test < ActiveSupport::TestCase
  setup do
    @hans = create_human(email: "zg-#{SecureRandom.hex(3)}@t.local")
  end

  def gesehen(record, typ, vor:)
    ActorView.create!(actor: @hans, viewable_type: typ, viewable_id: record.id.to_s,
                      viewed_at: vor.ago, duration_ms: 1000)
  end

  test "#1974: die juengsten Aufrufe, entdoppelt, in der Reihenfolge des Aufrufs" do
    alt   = Task.create!(title: "Alt",   creator: @hans, status: :open)
    mitte = Task.create!(title: "Mitte", creator: @hans, status: :open)
    neu   = Task.create!(title: "Neu",   creator: @hans, status: :open)
    gesehen(alt, "Task", vor: 3.days)
    gesehen(mitte, "Task", vor: 2.days)
    gesehen(alt, "Task", vor: 90.minutes)   # derselbe Eintrag, zweite Ansicht
    gesehen(neu, "Task", vor: 1.hour)

    ids = ZuletztGeoeffnet.eintraege(@hans, art: "task", anzahl: 5).map(&:id)
    assert_equal [ neu.id, alt.id, mitte.id ], ids,
                 "die zweite Ansicht hebt die alte Aufgabe nach vorn, ohne sie zu verdoppeln"
  end

  test "#1974: die Laenge begrenzt die Liste" do
    3.times do |i|
      t = Task.create!(title: "T#{i}", creator: @hans, status: :open)
      gesehen(t, "Task", vor: (3 - i).hours)
    end
    assert_equal 2, ZuletztGeoeffnet.eintraege(@hans, art: "task", anzahl: 2).size
    assert_equal 0, ZuletztGeoeffnet.eintraege(@hans, art: "task", anzahl: 0).size
  end

  test "#1974: inzwischen Geloeschtes faellt weg, statt die Leiste zu sprengen" do
    bleibt = Task.create!(title: "Bleibt", creator: @hans, status: :open)
    weg    = Task.create!(title: "Weg",    creator: @hans, status: :open)
    gesehen(bleibt, "Task", vor: 2.hours)
    gesehen(weg, "Task", vor: 1.hour)
    weg.destroy

    assert_equal [ bleibt.id ], ZuletztGeoeffnet.eintraege(@hans, art: "task", anzahl: 5).map(&:id)
  end

  test "#1974: eine unbekannte Art liefert nichts, statt zu scheitern" do
    assert_equal [], ZuletztGeoeffnet.eintraege(@hans, art: "grundstueck", anzahl: 5)
    assert_not ZuletztGeoeffnet.kennt?("grundstueck")
  end

  # Die Themen-Art behaelt ihre Hochrechnung: Wer eine Aufgabe des Themas
  # oeffnet, hebt damit das Thema (Topic.recently_opened_for, #435).
  test "#1974: bei Themen zaehlt auch der Aufruf einer Aufgabe des Themas" do
    thema = create_topic(creator: @hans, name: "Hochrechnung")
    task  = Task.create!(title: "Im Thema", creator: @hans, status: :open)
    TaskTopic.create!(task: task, topic: thema, position: 1)
    gesehen(task, "Task", vor: 1.hour)

    assert_equal [ thema.id ], ZuletztGeoeffnet.eintraege(@hans, art: "topic", anzahl: 5).map(&:id)
  end

  test "#1974: nur Arten mit Stempel-Daten stehen im Verzeichnis" do
    # #2962: person und awaiting für die Untermenüs der Leiste.
    assert_equal %w[topic task knowledge person awaiting source stack], ZuletztGeoeffnet.schluessel
    # #2962: Jeder Leisten-Eintrag mit Untermenü zeigt auf eine bekannte Art.
    ZuletztGeoeffnet::LEISTE.each_value { |art| assert ZuletztGeoeffnet.kennt?(art), "Leiste nennt unbekannte Art #{art}" }
    ZuletztGeoeffnet.schluessel.each do |art|
      beschreibung = ZuletztGeoeffnet[art]
      assert beschreibung.label_key.present?, "#{art} ohne Beschriftung"
      assert beschreibung.icon.present?,      "#{art} ohne Symbol"
      assert beschreibung.zeile.present?,     "#{art} ohne Zeile"
    end
  end

  # ── Vorlieben ───────────────────────────────────────────────────────────
  test "#1974: eine Liste braucht gueltiges Token, bekannte Art und eine Laenge" do
    @hans.pruefe_vorlieben("sidebar_recent_lists" => {
      "a1b2c3d4" => { "art" => "task",        "anzahl" => "7" },
      "deadbeef" => { "art" => "grundstueck", "anzahl" => "5" },   # Art unbekannt
      "kaputt"   => { "art" => "task",        "anzahl" => "5" },   # Token ungueltig
      "00112233" => { "art" => "source",      "anzahl" => "999" }  # Laenge gekappt
    })
    listen = @hans.pref_sidebar_recent_lists
    assert_equal %w[00112233 a1b2c3d4], listen.keys.sort
    assert_equal({ "art" => "task", "anzahl" => 7 }, listen["a1b2c3d4"])
    assert_equal ActorPreferences::SIDEBAR_RECENT_MAX, listen["00112233"]["anzahl"]
  end

  test "#1974: das Layout fuehrt nur Listen, die es auch gibt" do
    @hans.pruefe_vorlieben(
      "sidebar_recent_lists" => { "a1b2c3d4" => { "art" => "task", "anzahl" => 5 } },
      "sidebar_layout" => { "pinned" => "recent:a1b2c3d4,recent:ffffffff", "scroll" => "", "hidden" => "" }
    )
    @hans.save!
    assert_includes @hans.pref_sidebar_layout["pinned"], "recent:a1b2c3d4"
    assert_not_includes @hans.pref_sidebar_layout["pinned"], "recent:ffffffff",
                        "eine Liste ohne Beschreibung gehoert nicht ins Layout"
  end
end
