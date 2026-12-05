require "test_helper"

# #2746 (aus #2744): Steht eine a)/(1)-Gliederung direkt unter einer
# Textzeile, zählten die Absatz-Anker weniger Blöcke, als der Render
# anzeigt (Antwort aus #2743: 10 gegen 13). Anker danach trafen den
# falschen Absatz. Jetzt beginnt die Anker-Zählung dort einen Block, wo
# convert_legal_enumerations einen beginnt — dieselbe Regel, keine Kopie.
class AnkerGliederung2746Test < ActiveSupport::TestCase
  def anker_bloecke(md)
    KnowledgeBlockAnchor.new(nil, actor: nil).send(:block_line_indices, md)
                        .map { |ix| ix.map { |i| md.lines[i] }.join }
  end

  def dom_bloecke(md)
    Nokogiri::HTML.fragment(KnowledgeMarkdown.render(md)).css("[id^=block-]").map(&:text)
  end

  # Gleich viele Blöcke, und der n-te Anker-Block ist der n-te DOM-Block.
  def assert_deckungsgleich(md)
    anker = anker_bloecke(md)
    dom = dom_bloecke(md)
    assert_equal dom.size, anker.size, "Anker: #{anker.inspect}\nDOM: #{dom.inspect}"
    anker.zip(dom).each do |a, d|
      erstes = a.gsub(/\A\s*(?:\#+|\(\d+\)|[a-z]{1,2}\)|[-*+]|\d+\.)\s+/, "").gsub(/[*_]/, "").split.first
      assert_includes d, erstes, "Anker-Block #{a.inspect} ≠ DOM-Block #{d.inspect}"
    end
  end

  test "Aufbau wie die Antwort aus #2743: a)-Liste direkt unter einer Zeile" do
    md = <<~MD
      Einleitung.

      **Zwei Stellen**
      1. **Erstens** prüft nur etwas.
      2. **Zweitens** rechnet anders.
         Folgezeile mit Betrag.

      **Vorschlag**
      a) **Alpha:** die Fläche zählt mit.
      b) **Beta:** der Hinweis entfällt.
      c) **Gamma:** später.

      Empfehlung: **a) und b)**, c) später.
    MD
    assert_deckungsgleich(md)
    assert_equal 9, anker_bloecke(md).size
  end

  test "(n) mit eingerückten a), Folgezeile, Spiegelstrich und Text danach" do
    md = "**Titel**\n(1) eins\n   a) aa\n   Folge\n   b) bb\n(2) zwei\n- x\nText danach\n\nc) drittens\nlazy\n"
    assert_deckungsgleich(md)
  end

  test "ohne Gliederung bleibt alles wie vorher" do
    md = "Absatz eins\nnoch eins\n\n- a\n- b\n\n# Kopf\n\n```\na) im Code\n```\n\nEnde\n"
    assert_deckungsgleich(md)
    assert_equal 5, anker_bloecke(md).size
  end

  test "ensure! setzt den Anker an den Absatz nach der Gliederung" do
    task = Task.new(description: "**Vorschlag**\na) eins\nb) zwei\n\nDanach.\n")
    def task.update!(attrs) = assign_attributes(attrs)
    id = KnowledgeBlockAnchor.new(task, actor: nil).ensure!(4)
    assert_equal "Danach. ^#{id}", task.description.lines.last.strip
  end
end
