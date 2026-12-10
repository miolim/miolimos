# #2844 (aus immoOS #1800 übernommen; Hans: „Speicher-Button immer grün und
# rechts. Außerdem eine Zeile Abstand zum letzten Feld. … Das bitte auch als
# Regel hinterlegen.")
#
# Die Regel (Wächter test/views/speichern_knopf_1800_test.rb):
#   - Der Speichern-Knopf eines Formulars ist GRÜN (bg-emerald-600, weiße Schrift)
#     und steht RECHTS.
#   - Über ihm eine Zeile Abstand zum letzten Feld (pt-3).
#   - Weitere Knöpfe (Abbrechen, Löschen …) stehen links daneben.
#
# Einzeilige Eingaben (ein Feld + Knopf in einer Zeile) brauchen keine eigene
# Zeile — dort ist der Knopf grün und steht am rechten Ende der Zeile.
module FormularHelper
  SPEICHERN_KLASSE = "px-2 py-1 rounded bg-emerald-600 text-white text-xs hover:bg-emerald-700 cursor-pointer border-0".freeze

  # Die Knopfzeile am Ende eines Formulars.
  #
  #   <%= ui_speichern_zeile :zahlungsregel_speichern %>
  #   <%= ui_speichern_zeile :wartepunkt_speichern, daneben: ui_link(:wartepunkt_abbrechen, …) %>
  #
  # daneben — weitere Knöpfe, links vom Speichern-Knopf (rechtsbündig mit ihm)
  # links   — Inhalt am linken Rand der Zeile (z. B. ein Löschen-Knopf)
  # Alle übrigen Optionen gehen an den Knopf (form:, data:, name:, value: …).
  def ui_speichern_zeile(schluessel, daneben: nil, links: nil, **knopf_optionen, &block)
    klasse = [SPEICHERN_KLASSE, knopf_optionen.delete(:class)].compact.join(" ")
    knopf = ui_button(schluessel, type: :submit, class: klasse, **knopf_optionen, &block)
    content_tag(:div, safe_join([links, content_tag(:span, nil, class: "ml-auto"), daneben, knopf].compact),
                class: "flex items-center gap-2 pt-3", data: { speichern_zeile: true })
  end
end
