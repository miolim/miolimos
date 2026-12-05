require "test_helper"

# #2744 (Hans): „Ich würde immer die Nummer aus dem Rohtext rendern." Und die
# Übersteuerung: „… nur auf die Punkte 4. und 7. eingehen".
class ListenNummern2744Test < ActiveSupport::TestCase
  def ol(md) = Nokogiri::HTML.fragment(KnowledgeMarkdown.render(md)).css("ol")

  test "nach einem Absatz geht die Liste mit ihrer Nummer weiter" do
    listen = ol("1. eins\n2. zwei\n\nAbsatz\n\n3. drei\n4. vier\n")
    assert_nil listen[0]["start"]
    assert_equal "3", listen[1]["start"]
  end

  test "nicht fortlaufend: jede Nummer woertlich" do
    punkte = ol("Nur:\n\n4. vier\n7. sieben\n").first.css("> li")
    assert_equal %w[4 7], punkte.map { |li| li["value"] }
    assert_equal %w[vier sieben], punkte.map { |li| li.text.strip }
  end

  test "faule Nummerierung (jede Zeile 1.) zaehlt weiter" do
    liste = ol("x\n\n1. a\n1. b\n1. c\n").first
    assert_nil liste["start"]
    assert liste.css("li").none? { |li| li["value"] }
  end

  test "a)-Gliederung beginnt beim Buchstaben aus dem Rohtext" do
    liste = ol("x\n\nc) drittens\nd) viertens\n").first
    assert_equal "legal-paren-alpha", liste["class"]
    assert_equal "3", liste["start"]
  end

  # Der Fall aus #2743: die eingerueckte Folgezeile unter a) beendete die
  # Liste, und b) begann als neue Liste wieder bei „a)".
  test "eingerueckte Folgezeile bleibt im Punkt, b) bleibt b)" do
    listen = ol("**Vorschlag**\na) eins\n   Folge\nb) zwei\nc) drei\n")
    assert_equal 1, listen.size
    assert_equal 3, listen.first.css("> li").size
    assert_includes listen.first.css("> li").first.text, "Folge"
  end

  test "a) eingerueckt unter (n) bleibt Unterpunkt" do
    unter = ol("(2) zwei\n(3) drei\n   b) bee\n   Folge\n")
    assert_equal "2", unter.first["start"]
    assert_equal "legal-paren-alpha", unter[1]["class"]
    assert_equal "2", unter[1]["start"]
  end

  test "keine Marke bleibt stehen, auch nicht im Code" do
    [ "```\n3. code\n```\n", "    3. eingerueckt\n", "Text\n\n5. fuenf\n" ].each do |md|
      assert_not_includes KnowledgeMarkdown.render(md), "⟦", md
    end
  end

  test "auch der schmale Renderer (Aufgaben-Kommentare)" do
    html = ApplicationController.helpers.render_inline_markdown("Nur:\n\n4. vier\n7. sieben\n")
    assert_includes html, 'value="7"'
    assert_not_includes html, "⟦"
  end
end
