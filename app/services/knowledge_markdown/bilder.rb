# #1930 (aus immoOS #1924; Hans dort: „Weder in der vorherigen Antwort noch in
# dieser Antwort kann ich die Bilder öffnen, weder mit einfachem Klick noch mit
# STRG-Klick.")
#
# In der Aufgaben-Card nachgemessen: Die Vorschaubilder der ANHANG-LISTE stecken
# in einem Link (`tasks/_attachments`, `target="_blank"`) und öffnen sich
# einwandfrei. Ein Bild im Antwort-Text dagegen steht als nacktes `<img>` im
# `markdown-body` — ohne Link kann ein Klick dort nichts bewirken, mit oder ohne
# Zusatztaste. Der Server liefert die Datei die ganze Zeit mit 200 aus; es fehlte
# nur das Anklickbare.
#
# #1835 hat für Antworten geregelt, wohin ein LINK gehört (Card, neuer Tab,
# ganze Seite) — Bilder waren davon nie erfasst, weil Markdown aus
# `![…](…)` gar keinen Link erzeugt. Hier bekommt jedes Bild einen Rahmen-Link
# auf sich selbst: neuer Tab, genau wie die Anhang-Liste. Damit gilt dieselbe
# Regel überall, und Strg/Cmd-Klick tut wieder das, was der Browser verspricht.
class KnowledgeMarkdown
  module Bilder
    # `data:`-Quellen lässt Chromium in einem neuen Tab nicht öffnen — ein
    # Rahmen-Link wäre dort eine Attrappe.
    NICHT_OEFFENBAR = /\A(?:data|blob):/i

    module_function

    def verlinken(html)
      html.gsub(/(<a\b[^>]*>\s*)?<img\b([^>]*?)\/?>/m) do
        schon_verlinkt = Regexp.last_match(1)
        attribute      = Regexp.last_match(2)
        bild           = "<img#{attribute}>"
        # Steht das Bild bereits in einem Link (`[![alt](bild)](ziel)`), gilt
        # dessen Ziel — nicht das Bild selbst.
        next "#{schon_verlinkt}#{bild}" if schon_verlinkt

        quelle = attribute[/\ssrc="([^"]*)"/, 1]
        next bild if quelle.blank? || quelle.match?(NICHT_OEFFENBAR)

        %(<a href="#{quelle}" target="_blank" rel="noopener" class="markdown-bild">#{bild}</a>)
      end.html_safe
    end
  end
end
