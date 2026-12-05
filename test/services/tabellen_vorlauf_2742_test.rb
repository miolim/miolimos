require "test_helper"

# #2742 (Hans): „In dieser Antwort wird die Tabelle nicht korrekt formatiert.
# Ist das ein generelles Problem?" — Ja: eine Tabelle direkt unter einer
# Textzeile (ohne Leerzeile) las Redcarpet als Absatztext.
class TabellenVorlauf2742Test < ActiveSupport::TestCase
  OHNE_LEERZEILE = "**Begriffe**\n| Begriff | Bedeutung |\n|---|---|\n| Hinweis | ein Befund |\n\nDanach.\n"

  test "Tabelle direkt unter Text wird eine Tabelle" do
    html = Nokogiri::HTML.fragment(KnowledgeMarkdown.render(OHNE_LEERZEILE))
    assert_equal 1, html.css("table").size
    assert_equal %w[Begriff Bedeutung], html.css("th").map(&:text)
    assert_equal "Begriffe", html.at_css("p strong").text
    assert_no_match(/\|---/, html.to_html)
  end

  test "mit Leerzeile, ohne Rand-Striche und ausgerichtet geht es weiter" do
    [ "Text\n\n| A | B |\n|---|---|\n| 1 | 2 |\n",
      "Text\nA | B\n--- | ---\n1 | 2\n",
      "Text\n| A | B |\n|:--|--:|\n| 1 | 2 |\n" ].each do |md|
      assert_equal 1, Nokogiri::HTML.fragment(KnowledgeMarkdown.render(md)).css("table").size, md
    end
  end

  test "im Codeblock bleibt alles, wie es ist" do
    md = "```\nText\n| A | B |\n|---|---|\n```\n"
    assert_equal md, KnowledgeMarkdown::TabellenVorlauf.leerzeile_davor(md)
  end

  test "Text mit senkrechtem Strich ohne Trennzeile ist keine Tabelle" do
    md = "Ja | Nein\nweiter im Text\n"
    assert_equal md, KnowledgeMarkdown::TabellenVorlauf.leerzeile_davor(md)
  end

  # Sonst zählt der Anker Absatz + Tabelle als einen Block, der Render als
  # zwei — und jeder Anker danach zeigte auf den falschen Absatz.
  test "Anker-Bloecke und Render-Bloecke stimmen ueberein" do
    md = "Vorweg.\n**Begriffe**\n| A | B |\n|---|---|\n| 1 | 2 |\n\nDanach.\n"
    render_ids = Nokogiri::HTML.fragment(KnowledgeMarkdown.render(md)).css("[id^='block-']").size
    assert_equal render_ids, KnowledgeBlockAnchor.allocate.send(:block_line_indices, md).size
  end

  test "auch der schmale Renderer (Aufgaben-Kommentare)" do
    html = ApplicationController.helpers.render_inline_markdown(OHNE_LEERZEILE)
    assert_includes html, "<table"
  end
end
