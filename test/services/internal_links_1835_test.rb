require "test_helper"

# #1835 (Hans über immoOS #1834): „Links in Aufgaben-Antworten öffnen im
# Antworten-Bereich (‚Content missing')." Der Antworten-Bereich ist ein
# Turbo-Frame; ein gewöhnlicher Link auf die eigene Anwendung landete darin.
class InternalLinks1835Test < ActiveSupport::TestCase
  Links = KnowledgeMarkdown::InternalLinks

  def anker(html, text = nil)
    doc = Nokogiri::HTML::DocumentFragment.parse(Links.annotate(html))
    text ? doc.css("a").find { |a| a.text == text } : doc.css("a").first
  end

  test "ein Link auf eine Card oeffnet sie im Stapel" do
    faelle = {
      "https://os.miolim.de/dashboard?stack=task%3A1445" => "task:1445",
      "/dashboard?stack=list:tasks,task:1445"            => "task:1445",
      "/tasks/1445"                                      => "task:1445",
      "/knowledge_items/5fa931a9-b030-4fe6-a25c-de0d429032c3" => "5fa931a9-b030-4fe6-a25c-de0d429032c3",
      "/topics/mein-thema"                               => "topic:mein-thema",
      "/awaitings/7"                                     => "awaiting:7",
      "/communications/9"                                => "communication:9",
      "/documents/3"                                     => "document:3",
      "/invoices/11"                                     => "invoice:11",
      "/inbox/106"                                       => "inboxitem:106",
      "/sources/luhmann-1992"                            => "src:luhmann-1992",
      "/bank_ledgers/2"                                  => "bankledger:2"
    }
    faelle.each do |href, kennung|
      a = anker(%(<a href="#{href}">x</a>))
      assert_equal kennung, a["data-target-uuid"], href
      assert_equal "click->blade-stack#openInStack", a["data-action"], href
      assert_equal href, a["href"], "das href bleibt — ohne Stapel navigiert der Browser damit"
    end
  end

  test "eine Datei oeffnet in einem neuen Tab" do
    ["/tasks/1445/attachments/108", "/invoices/3/pdf", "/documents/4/signed_pdf",
     "https://os.miolim.de/tasks/9/attachments/1", "/irgendwo/plan.pdf", "/bild.PNG"].each do |href|
      a = anker(%(<a href="#{href}">x</a>))
      assert_equal "_blank", a["target"], href
      assert_nil a["data-action"], href
    end
  end

  test "eine interne Adresse ohne Card navigiert die ganze Seite" do
    a = anker(%(<a href="/settings/profile">x</a>))
    assert_equal "_top", a["data-turbo-frame"]
    assert_nil a["data-action"]
  end

  test "externe Adressen, Anker und Mailto bleiben unberuehrt" do
    ["https://example.org/x", "#block-3", "mailto:hans@example.org", "tel:+4912345"].each do |href|
      a = anker(%(<a href="#{href}">x</a>))
      assert_nil a["data-action"], href
      assert_nil a["data-turbo-frame"], href
      assert_nil a["target"], href
    end
  end

  test "ein Link, der sein Verhalten schon mitbringt, wird nicht angefasst" do
    html = %(<a href="/tasks/1" data-action="click->blade-link#append" data-blade-link-kind-value="task">w</a>)
    a = anker(html)
    assert_equal "click->blade-link#append", a["data-action"]
    assert_nil a["data-target-uuid"]

    a = anker(%(<a href="/tasks/1" target="_blank">w</a>))
    assert_nil a["data-action"], "ein bewusst gesetztes target bleibt"
  end

  # Der Weg, den Hans gegangen ist: ein Link im Markdown einer Antwort.
  test "#1835: im gerenderten Antwort-Markdown traegt der Link sein Ziel" do
    html = KnowledgeMarkdown.render("Siehe https://os.miolim.de/dashboard?stack=task%3A1445 und [den Anhang](/tasks/1445/attachments/108).")
    doc = Nokogiri::HTML::DocumentFragment.parse(html)
    aufgabe = doc.css("a").find { |a| a["href"].to_s.include?("stack=task") }
    anhang  = doc.css("a").find { |a| a["href"].to_s.include?("attachments") }
    assert_equal "task:1445", aufgabe["data-target-uuid"]
    assert_equal "_blank", anhang["target"]
  end
end
