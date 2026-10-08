require "test_helper"

# #1851 (Hans): „Es soll eine Einstellung für einen Card-Typ sein, so wie die
# Breite bzw. anstatt der Breite. … In den Einstellungen muss es neben der
# Breite dann ein entsprechendes Häkchen geben, weil beide Werte erfasst
# werden können müssen."
#
# Also NEBEN der Breite: Das Häkchen sagt „nimm den freien Platz", die Breite
# bleibt als Untergrenze stehen.
class CardFullWidth1851Test < ActiveSupport::TestCase
  setup do
    @actor = HumanActor.create!(name: "Hans", email: "fw-#{SecureRandom.hex(3)}@t.local",
                                password: "secretsecret", role: :admin)
  end

  test "ohne Einstellung nimmt keine Kartenart den freien Platz" do
    assert_empty @actor.pref_card_full_width
    assert_not @actor.card_full_width?("task")
  end

  test "die gewaehlten Kartenarten werden gemerkt" do
    @actor.update_preferences("card_full_width" => [ "task", "list:topic" ])
    @actor.reload
    assert_equal [ "task", "list:topic" ], @actor.pref_card_full_width
    assert @actor.card_full_width?("task")
    assert @actor.card_full_width?(:task), "auch als Symbol gefragt"
    assert_not @actor.card_full_width?("topic")
  end

  # Die Breite daneben bleibt — sie ist die Untergrenze, nicht das Gegenteil.
  test "die Breite bleibt neben dem Haekchen erhalten" do
    @actor.update_preferences("card_widths" => { "task" => 42 }, "card_full_width" => [ "task" ])
    @actor.reload
    assert_equal 42.0, @actor.pref_card_widths["task"]
    assert @actor.card_full_width?("task")
  end

  test "das Haekchen laesst sich wieder entfernen" do
    @actor.update_preferences("card_full_width" => [ "task" ])
    @actor.update_preferences("card_full_width" => [])
    assert_empty @actor.reload.pref_card_full_width
  end

  # Die Kartenarten wachsen clientseitig (der Stapel leitet sie aus den
  # Stack-Kennungen ab) — deshalb keine Whitelist, aber eine Zeichen-Regel.
  test "unsinnige Eintraege fallen raus" do
    @actor.update_preferences("card_full_width" => [ "task", "<script>", "a" * 80, "list:topic" ])
    assert_equal [ "task", "list:topic" ], @actor.reload.pref_card_full_width
  end

  test "Dubletten werden zusammengefasst" do
    @actor.update_preferences("card_full_width" => [ "task", "task" ])
    assert_equal [ "task" ], @actor.reload.pref_card_full_width
  end

  # #1851 R1: Der Knopf in der Card schaltet dieselbe Einstellung. Beim
  # Abwaehlen der LETZTEN Kartenart schickt der Browser ein Formularfeld mit
  # leerem Wert (ein leeres Array laesst sich in einem Formular nicht senden) —
  # das muss als „nichts gewaehlt" ankommen, nicht als Kartenart namens "".
  test "ein leerer Formularwert schaltet alles ab" do
    @actor.update_preferences("card_full_width" => [ "task" ])
    @actor.update_preferences("card_full_width" => [ "" ])
    assert_empty @actor.reload.pref_card_full_width
  end

  test "ein leerer Wert neben echten Arten faellt einfach weg" do
    @actor.update_preferences("card_full_width" => [ "", "task" ])
    assert_equal [ "task" ], @actor.reload.pref_card_full_width
  end
end
