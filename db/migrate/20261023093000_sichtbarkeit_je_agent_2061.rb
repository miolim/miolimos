# #2061 (Hans): „Ich würde trotzdem norm_builder und norm_tester nicht
# gegenseitig die Aufgaben anschauen lassen. Kannst Du das einbauen, dass man
# das für die Agenten steuern kann?"
#
# Bisher sind ALLE Agenten von der Sichtbarkeit ausgenommen (#602:
# `visibility_exempt? = admin? || AgentActor`). Gemessen am 23.10.2026: Jeder
# der acht Agenten sah alle 1.821 Aufgaben und alle 43 Themen — ein
# menschliches Mitglied ohne Mitgliedschaft sieht 0 von 43.
#
# Das war Absicht, solange Agenten nur für Hans arbeiteten. Sobald zwei
# Agenten gegeneinander messen sollen (Pflege gegen Prüfung), ist es ein
# Problem: Der eine liest, was der andere zu prüfen hat.
#
# Darum ein Schalter JE AGENT. Vorgabe `false` — fremde Installationen und
# alle bestehenden Agenten verhalten sich unverändert. Wer ihn setzt, fällt
# unter dieselbe Regel wie ein menschliches Mitglied: eigene Objekte plus
# das, was an sichtbaren Themen hängt.
class SichtbarkeitJeAgent2061 < ActiveRecord::Migration[8.0]
  def change
    add_column :actors, :visibility_restricted, :boolean, default: false, null: false
  end
end
