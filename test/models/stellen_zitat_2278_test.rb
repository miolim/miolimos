require "test_helper"

# #2278 (Hans: „Bei Nebenfäden ist nicht immer ganz klar, was der Startpunkt
# war."): Fadenkopf nennt die Stelle bzw. die Antwort, an der der Faden hängt.
class StellenZitat2278Test < ActiveSupport::TestCase
  setup do
    @hans = create_human
    @task = Task.create!(title: "Z", creator: @hans, status: :open,
                         description: "Ein Satz mit ==gelb|dem Zielwort==^ab12cd34 und ==anderem==^ff00ff00.\n")
  end

  test "stellen_zitat liefert den markierten Wortlaut zum Anker, auch mit Farbe" do
    assert_equal "dem Zielwort", KnowledgeItem.stellen_zitat(@task, "ab12cd34")
    assert_equal "anderem", KnowledgeItem.stellen_zitat(@task, "ff00ff00")
  end

  test "stellen_zitat ist nil, wenn die Markierung fehlt oder kein Anker da ist" do
    assert_nil KnowledgeItem.stellen_zitat(@task, "00000000")
    assert_nil KnowledgeItem.stellen_zitat(@task, nil)
  end

  test "anriss: erste Zeile als Klartext, gekürzt" do
    antwort = KnowledgeItem.new(body: "\n**Erste** Zeile mit ==Markierung==^ab12cd34 und `code`.\nZweite Zeile.")
    assert_equal "Erste Zeile mit Markierung und code.", antwort.anriss
    lang = KnowledgeItem.new(body: "wort " * 40)
    assert_operator lang.anriss.length, :<=, 50
  end
end
