require "test_helper"

# #2844 (aus immoOS #1800 übernommen; Hans): „Speicher-Button immer grün und rechts … Das bitte auch
# als Regel hinterlegen." Der Wächter: Jeder Speichern-Knopf im Programm ist
# grün — als `ui_speichern_zeile` (eigene Zeile, rechts, Abstand zum letzten
# Feld) oder, bei einzeiligen Eingaben, als grüner `ui_button` am Zeilenende.
#
# Ausnahmen stehen unten MIT Grund. Wer eine neue braucht, schreibt den Grund
# dazu — sonst gilt die Regel.
class SpeichernKnopf1800Test < ActiveSupport::TestCase
  AUSNAHMEN = {
    # Reine Symbol-Knöpfe in der Werkzeugleiste des Wissens-/Aufgaben-Editors —
    # kein Formular-Knopf mit Beschriftung.
    "ki_speichern" => "Symbol in der Editor-Leiste",
    "ki_speichern_und_schliessen" => "Symbol in der Editor-Leiste",
    "beschreibung_speichern" => "Symbol in der Editor-Leiste",
    # Zweiter Knopf NEBEN dem grünen „Veröffentlichen" — zwei grüne Knöpfe
    # nebeneinander wären keine Regel mehr, sondern Rätselraten.
    "hilfe_als_entwurf_speichern" => "Nebenknopf neben dem grünen Veröffentlichen",
    # Beim Entwurf steht rechts daneben das grüne „Senden".
    "antwort_speichern" => "Nebenknopf neben dem grünen Senden"
  }.freeze

  test "jeder Speichern-Knopf ist grün (oder eine begründete Ausnahme)" do
    abweichend = []
    Dir[Rails.root.join("app/views/**/*.erb")].each do |datei|
      File.read(datei).scan(/ui_button[ (]:([a-z_]*speichern[a-z_]*)(.*?)%>/m) do |schluessel, rest|
        next if AUSNAHMEN.key?(schluessel) || rest.include?("bg-emerald-600")

        abweichend << "#{datei.delete_prefix("#{Rails.root}/")}: #{schluessel}"
      end
    end
    assert_empty abweichend, "Speichern-Knopf nicht grün — ui_speichern_zeile nehmen (app/helpers/formular_helper.rb):\n#{abweichend.join("\n")}"
  end

  test "ui_speichern_zeile: grün, rechts, eine Zeile Abstand, Nebenknöpfe links davon" do
    view = ApplicationController.new.view_context
    html = Nokogiri::HTML.fragment(view.ui_speichern_zeile(:wartepunkt_speichern, daneben: "<i>x</i>".html_safe))
    zeile = html.at_css("[data-speichern-zeile]")
    assert_includes zeile["class"], "pt-3", "eine Zeile Abstand zum letzten Feld"
    kinder = zeile.element_children
    assert_includes kinder[0]["class"], "ml-auto", "schiebt alles nach rechts"
    assert_equal "i", kinder[1].name, "Nebenknopf links vom Speichern-Knopf"
    knopf = kinder.last
    assert_equal "submit", knopf["type"]
    assert_includes knopf["class"], "bg-emerald-600"
  end
end
