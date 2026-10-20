require "test_helper"
require Rails.root.join("db/migrate/20261020084500_verlauf_am_card_kern_1992")

# #1992 (Hans: „Verlaufs-Behälter bitte nachziehen"): Der Verlauf hing an der
# Reiter-Variante der Einstiegsliste — eine Themen-Card hatte drei Verläufe.
# Die Regel aus #1927 sagt: definierend ist die Card, nicht der Reiter.
#
# Der Schlüssel entsteht im Browser (blade_stack_controller), geprüft wird
# dort; hier steht das Zusammenlegen der vorhandenen Einträge, weil daran
# zwei Dinge schiefgehen können: der eindeutige Index und die Obergrenze je
# Behälter.
class VerlaufAmCardKern1992Test < ActiveSupport::TestCase
  setup do
    @hans = HumanActor.create!(name: "Hans", email: "h-vk-#{SecureRandom.hex(3)}@t.local",
                               password: "secretsecret")
    @migration = VerlaufAmCardKern1992.new
    @migration.verbose = false
  end

  def snapshot!(key, tokens, saved_at: Time.current, pinned: false)
    StackSnapshot.create!(actor: @hans, history_key: key,
                          dedup_key: StackSnapshot.dedup_key_for([ tokens ]),
                          trail: [ tokens ], current: 0, pinned: pinned, saved_at: saved_at)
  end

  test "Reiter-Behaelter wandern auf den Kern" do
    snapshot!("stack.history.list:topic:zuria:agent", %w[list:topic:zuria:agent task:1])
    snapshot!("stack.history.list:topic:zuria:knowledge", %w[list:topic:zuria:knowledge task:2])
    @migration.up

    behaelter = StackSnapshot.where(actor: @hans).pluck(:history_key).uniq
    assert_equal [ "stack.history.list:topic:zuria" ], behaelter
    assert_equal 2, StackSnapshot.where(actor: @hans).count, "beide Stände bleiben erhalten"
  end

  test "ein Behaelter ohne Reiter bleibt, wie er ist" do
    snapshot!("stack.history.list:topic:zuria", %w[list:topic:zuria task:1])
    snapshot!("dashboard.stack.history", %w[list:dashboard])
    @migration.up
    assert_equal [ "dashboard.stack.history", "stack.history.list:topic:zuria" ],
                 StackSnapshot.where(actor: @hans).pluck(:history_key).uniq.sort
  end

  # Der Kern des Zusammenlegens: Zwei Einträge mit DERSELBEN End-Komposition
  # verletzen nach dem Umzug den eindeutigen Index.
  test "gleiche End-Komposition: der juengere gewinnt" do
    alt = snapshot!("stack.history.list:topic:zuria:agent", %w[list:topic:zuria task:7],
                    saved_at: 2.days.ago)
    neu = snapshot!("stack.history.list:topic:zuria", %w[list:topic:zuria task:7],
                    saved_at: 1.hour.ago)
    @migration.up

    assert_nil StackSnapshot.find_by(id: alt.id), "der ältere fällt weg"
    assert StackSnapshot.exists?(id: neu.id)
  end

  # Gepinnt ist eine Aussage des Nutzers — sie darf beim Zusammenlegen nicht
  # verloren gehen, auch wenn der gepinnte Eintrag der ältere ist.
  test "gepinnt ueberlebt das Zusammenlegen" do
    snapshot!("stack.history.list:topic:zuria:agent", %w[list:topic:zuria task:7],
              saved_at: 2.days.ago, pinned: true)
    neu = snapshot!("stack.history.list:topic:zuria", %w[list:topic:zuria task:7],
                    saved_at: 1.hour.ago)
    @migration.up
    assert neu.reload.pinned, "die Markierung wandert auf den bleibenden Eintrag"
  end

  test "nach dem Zusammenlegen gilt die Obergrenze je Behaelter" do
    (StackSnapshot::MAX_RECENT + 4).times do |i|
      key = i.even? ? "stack.history.list:topic:zuria" : "stack.history.list:topic:zuria:agent"
      snapshot!(key, [ "list:topic:zuria", "task:#{i}" ], saved_at: i.minutes.ago)
    end
    @migration.up
    assert_equal StackSnapshot::MAX_RECENT,
                 StackSnapshot.where(actor: @hans, history_key: "stack.history.list:topic:zuria").count
  end
end
