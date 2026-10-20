# #1992 (Hans: „Verlaufs-Behälter bitte nachziehen"): Der Verlaufs-Behälter
# hing an der Reiter-Variante der Einstiegsliste — eine Themen-Card hatte
# dadurch drei Verläufe (`stack.history.list:topic:x`, `…:x:agent`,
# `…:x:knowledge`). Das widerspricht der Regel aus #1927: „definierend ist nur
# die Card, nicht der Reiter."
#
# Der Client schreibt ab jetzt auf den Kern (blade_stack_controller
# #_effectiveHistoryKey). Diese Migration zieht die vorhandenen Einträge mit
# um, damit der Verlauf nicht scheinbar leer ist. Gemessen vor dem Schreiben:
# 52 Themen-Snapshots in 12 Behältern, davon 5 mit Reiter-Suffix.
#
# Zwei Dinge müssen dabei stimmen:
#   1. Der eindeutige Index (actor, history_key, dedup_key) — beim
#      Zusammenlegen können zwei Einträge dieselbe End-Komposition haben.
#      Dann gewinnt der jüngere, der ältere fällt weg (dieselbe Regel wie in
#      StackSnapshot.record!).
#   2. Nach dem Zusammenlegen kann ein Behälter mehr als MAX_RECENT
#      ungepinnte Einträge haben — deshalb am Ende je Behälter trimmen.
class VerlaufAmCardKern1992 < ActiveRecord::Migration[8.0]
  MUSTER = "stack.history.list:topic:%".freeze

  def up
    # Postgres kennt `\A`/`\z` nicht — welcher Eintrag einen Reiter trägt,
    # entscheidet deshalb Ruby. Die Menge ist klein (gemessen: 52 Einträge).
    betroffen = StackSnapshot.where("history_key LIKE ?", MUSTER)
                             .order(saved_at: :desc).to_a
                             .select { |s| s.history_key.count(":") > 2 }
    return if betroffen.empty?

    betroffen.each do |snap|
      kern = snap.history_key[/\Astack\.history\.list:topic:[^:]+/]
      next if kern.blank? || kern == snap.history_key

      schon_da = StackSnapshot.where(actor_id: snap.actor_id, history_key: kern,
                                     dedup_key: snap.dedup_key).first
      if schon_da
        # Jüngerer gewinnt; `pinned` ist ODER-Semantik wie in record!.
        schon_da.update_columns(pinned: schon_da.pinned || snap.pinned) if snap.pinned
        snap.delete
      else
        snap.update_columns(history_key: kern)
      end
    end

    StackSnapshot.where("history_key LIKE ?", MUSTER)
                 .distinct.pluck(:actor_id, :history_key).each do |actor_id, key|
      StackSnapshot.trim!(Actor.find(actor_id), key)
    end
  end

  # Zurück geht es nicht: Welcher Reiter einmal am Behälter stand, steht
  # nirgends mehr. Der Verlauf ist eine Bequemlichkeit, kein Datenbestand —
  # ein Rückweg, der raten müsste, wäre schlechter als keiner.
  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
