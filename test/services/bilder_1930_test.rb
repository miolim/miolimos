require "test_helper"

# #1930 (aus immoOS #1924; Hans dort): „Weder in der vorherigen Antwort noch in
# dieser Antwort kann ich die Bilder öffnen, weder mit einfachem Klick noch mit
# STRG-Klick."
#
# Gemessen in der Aufgaben-Card: Die Anhang-Liste verlinkt ihre Vorschaubilder
# (`tasks/_attachments`), ein Bild im Antwort-Text stand als nacktes `<img>` im
# `markdown-body`. Ohne Link kann ein Klick nichts bewirken — #1835 hatte die
# LINKS in Antworten geregelt, Bilder nie.
class Bilder1930Test < ActiveSupport::TestCase
  Bilder = KnowledgeMarkdown::Bilder

  def bild(html)
    Nokogiri::HTML::DocumentFragment.parse(Bilder.verlinken(html)).css("img").first
  end

  test "ein Bild bekommt einen Rahmen-Link auf sich selbst" do
    b = bild(%(<p><img src="/tasks/1924/attachments/131" alt="Variante A"></p>))
    a = b.parent
    assert_equal "a", a.name, "das Bild muss in einem Link stecken"
    assert_equal "/tasks/1924/attachments/131", a["href"]
    assert_equal "_blank", a["target"]
    assert_equal "noopener", a["rel"]
  end

  test "ein bereits verlinktes Bild bleibt unangetastet" do
    html = %(<a href="/anderswo"><img src="/tasks/1/attachments/2" alt="x"></a>)
    assert_equal html, Bilder.verlinken(html)
  end

  test "data- und blob-Quellen werden nicht verlinkt" do
    %w[data:image/png;base64,iVBORw0KGgo= blob:https://os.miolim.de/abc].each do |quelle|
      html = %(<p><img src="#{quelle}" alt="x"></p>)
      assert_equal "p", bild(html).parent.name,
                   "#{quelle} laesst sich in keinem Tab oeffnen — kein Attrappen-Link"
    end
  end

  test "ein Bild ohne Quelle bleibt wie es ist" do
    assert_equal %(<img alt="x">), Bilder.verlinken(%(<img alt="x">))
  end

  test "mehrere Bilder in einem Text werden alle verlinkt" do
    html = %(<p><img src="/a.png"></p><p><img src="/b.png"></p>)
    doc = Nokogiri::HTML::DocumentFragment.parse(Bilder.verlinken(html))
    assert_equal [ "/a.png", "/b.png" ], doc.css("a").map { |a| a["href"] }
  end

  # Der Weg, den Hans gegangen ist: ein Bild im Markdown einer Antwort.
  test "#1930: im gerenderten Antwort-Markdown ist das Bild anklickbar" do
    html = KnowledgeMarkdown.render("Hier das Bild:\n\n![Variante A](/tasks/1924/attachments/131)")
    doc = Nokogiri::HTML::DocumentFragment.parse(html)
    a = doc.css("a").find { |x| x["href"].to_s.include?("attachments/131") }
    assert_not_nil a, "das Bild muss im gerenderten Markdown einen Link tragen"
    assert_equal "_blank", a["target"]
    assert_equal 1, a.css("img").size
  end

  # Ein verlinktes Bild im Markdown (`[![alt](bild)](ziel)`) behält sein Ziel.
  test "#1930: ein bewusst gesetztes Linkziel gewinnt" do
    html = KnowledgeMarkdown.render("[![Variante A](/tasks/1924/attachments/131)](/tasks/1924)")
    doc = Nokogiri::HTML::DocumentFragment.parse(html)
    a = doc.css("a").find { |x| x.css("img").any? }
    assert_not_nil a
    assert_not_equal "/tasks/1924/attachments/131", a["href"],
                     "das Bild darf das gewaehlte Ziel nicht ueberschreiben"
  end
end
