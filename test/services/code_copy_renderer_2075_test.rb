require "test_helper"

# #2075 (Hans): Kopier-Knopf an Code-Blöcken. Der Anlass war ein eingerückter
# Befehlsblock in einer Antwort, den er auf dem Handy von Hand markieren
# musste.
#
# Die Tests halten die vier Entscheidungen fest, die im Markup stecken —
# jede davon könnte ein späterer Umbau versehentlich kippen.
class CodeCopyRenderer2075Test < ActiveSupport::TestCase
  def render(md) = KnowledgeMarkdown.new(md).render

  test "ein Zaun-Block bekommt den Knopf" do
    html = render("```\nsudo nginx -t\n```")
    assert_includes html, 'data-controller="copy-clipboard"'
    # Der Pfeil steht im Attribut als `&gt;` (Nokogiri serialisiert das HTML
    # nach inject_block_ids neu); der Browser liest daraus wieder `->`.
    # Darum auf den stabilen Teil pruefen, nicht auf die rohen Bytes.
    assert_includes html, "copy-clipboard#copy"
    assert_includes html, 'data-copy-clipboard-target="content"'
  end

  # Mein nginx-Block in #2073 war eingerückt, nicht eingezäunt — genau der
  # Fall, der Hans die Arbeit gemacht hat.
  test "ein eingerueckter Block bekommt den Knopf auch" do
    html = render("Erst Text.\n\n    sudo systemctl reload nginx\n")
    assert_includes html, "copy-clipboard"
    assert_includes html, "sudo systemctl reload nginx"
  end

  # Entscheidung 1: Der Code steht NICHT zusaetzlich in einem Attribut.
  test "der Code-Text steht nur einmal im HTML" do
    html = render("```\nGEHEIMWORT\n```")
    assert_equal 1, html.scan("GEHEIMWORT").size,
                 "Code im Attribut UND im Element waere doppelt und bei " \
                 "Anfuehrungszeichen zerbrechlich"
  end

  # Entscheidung 3: Kein Leerraum zwischen <pre>, Knopf und <code> — in einem
  # <pre> ist jeder Umbruch sichtbar.
  test "dem Code geht keine Leerzeile voran" do
    html = render("```\nerste Zeile\n```")
    inhalt = html[/<code[^>]*>(.*?)<\/code>/m, 1]
    assert inhalt, "kein <code> gefunden"
    assert inhalt.start_with?("erste Zeile"),
           "der Code-Inhalt beginnt mit Leerraum: #{inhalt[0, 20].inspect}"
    assert_match(/<\/button><\/span><code/, html, "Knopfleiste und <code> muessen direkt aneinander stehen")
  end

  # Entscheidung: Code IM SATZ bleibt ohne Knopf.
  test "Code im Satz bekommt keinen Knopf" do
    html = render("Ein Absatz mit `inline` Code.")
    assert_includes html, "<code>inline</code>"
    assert_not_includes html, "copy-clipboard"
  end

  test "Sonderzeichen im Code werden maskiert" do
    html = render("```\n<script>alert(\"x\")</script>\n```")
    assert_includes html, "&lt;script&gt;"
    assert_not_includes html, "<script>alert"
  end

  test "die Sprache eines Zaun-Blocks bleibt als Klasse erhalten" do
    html = render("```ruby\nputs 1\n```")
    assert_includes html, 'class="language-ruby"'
  end

  # Der Knopf traegt seinen Text vom Server (aria-label/title/Toast) und
  # haengt damit nicht an der JS-Übersetzung.
  test "Beschriftung und Rueckmeldung kommen aus den Locales" do
    html = render("```\nx\n```")
    assert_includes html, %(aria-label="#{I18n.t('shared.code_copy.copy')}")
    assert_includes html, %(data-copy-clipboard-toast-value="#{I18n.t('shared.code_copy.copied')}")
  end

  test "de und en sind gepflegt" do
    %w[de en].each do |locale|
      I18n.with_locale(locale) do
        assert I18n.t("shared.code_copy.copy", default: nil).present?, "#{locale}: copy fehlt"
        assert I18n.t("shared.code_copy.copied", default: nil).present?, "#{locale}: copied fehlt"
      end
    end
  end

  # #2075: Die Cache-Version von Hand zu pflegen hat zweimal am selben Tag
  # nicht funktioniert - beim zweiten Mal zeigte der Browser die alte Fassung,
  # und ich verdaechtigte erst mein CSS. Jetzt haengt der Schluessel an einem
  # Fingerabdruck der Pipeline-Dateien; dieser Test schuetzt die Mechanik.
  test "die Cache-Version traegt einen Fingerabdruck der Pipeline" do
    assert_match(/\A\d+-[0-9a-f]{12}\z/, KnowledgeMarkdown::RENDER_CACHE_VERSION,
                 "ohne Fingerabdruck ueberlebt alter Zwischenspeicher eine Markup-Aenderung")
  end

  test "der Fingerabdruck ist stabil, aber inhaltsabhaengig" do
    a = KnowledgeMarkdown.pipeline_fingerabdruck
    assert_equal a, KnowledgeMarkdown.pipeline_fingerabdruck, "zweimal gerechnet, zweimal gleich"
    assert_equal 12, a.length
  end

  # Die Markierungs-Anker haengen an der Block-Nummerierung. `pre` zaehlt
  # dort nicht mit — das zusaetzliche Markup darf daran nichts aendern.
  test "die Block-Nummerierung bleibt unberuehrt" do
    md = "Erster Absatz.\n\n```\ncode\n```\n\nZweiter Absatz.\n"
    nummern = render(md).scan(/data-block-id="(\d+)"/).flatten
    ohne_code = KnowledgeMarkdown.new("Erster Absatz.\n\nZweiter Absatz.\n")
                                 .render.scan(/data-block-id="(\d+)"/).flatten
    assert_equal ohne_code, nummern,
                 "ein Code-Block darf die Nummerierung der Absaetze nicht verschieben"
  end

  # #2320 (Hans): Umbruch-Knopf neben dem Kopier-Knopf; die Wahl gilt global
  # (Cookie -> Klasse auf <html>), der Knopf traegt also keinen eigenen Zustand.
  test "#2320: ein Codeblock bekommt den Umbruch-Knopf" do
    html = render("```\nsehr lange Zeile\n```")
    assert_includes html, 'data-controller="code-wrap"'
    assert_includes html, "code-wrap#toggle"
    assert_includes html, "code-leiste"
    assert_equal 1, html.scan("sehr lange Zeile").size
  end

  test "#2320: Code im Satz bekommt auch keinen Umbruch-Knopf" do
    assert_not_includes render("Ein `inline` Wort."), "code-wrap"
  end
end
