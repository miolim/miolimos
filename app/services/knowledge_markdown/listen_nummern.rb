# #2744 (Hans): „Wenn Nummerierungen durch einen Absatz getrennt werden,
# beginnen sie unabhängig von der Nummer im Text von vorn … Ich würde immer
# die Nummer aus dem Rohtext rendern." Und: „Wie könnte eine Syntax zur
# Übersteuerung aussehen, etwa wenn man in einer Antwort nur auf die Punkte
# 4. und 7. eingehen will?"
#
# Redcarpet wirft die Nummern weg: jede <ol> beginnt bei 1. Deshalb stempeln
# wir die Rohtext-Nummer VOR dem Rendern als Marke in jeden Listenpunkt und
# setzen sie danach als HTML-Attribut:
#
#   fortlaufend (3, 4, 5) oder „faul“ (1, 1, 1) → <ol start="3">, weiterzählen
#   sonst (4, 7)                              → jede Nummer wörtlich (<li value>)
#
# Damit braucht es keine eigene Syntax: Wer 4. und 7. schreibt, bekommt 4. und
# 7. Die übliche Schreibweise „jede Zeile 1.“ zählt weiter wie bisher.
class KnowledgeMarkdown
  module ListenNummern
    MARKE    = /⟦N(\d+)⟧/
    PUNKT    = /\A(\s*)(\d{1,9})\.([ \t]+)((?:⟦L[PA]⟧)?)(.+)\z/
    FENCE    = /\A\s*(```|~~~)/

    module_function

    # Vor dem Rendern: Marke hinter die Nummer (und hinter eine #561-Marke,
    # die apply_legal_list_classes direkt hinter <li> erwartet).
    def markieren(md)
      in_code = false
      md.to_s.split("\n", -1).map do |zeile|
        if zeile.match?(FENCE)
          in_code = !in_code
          zeile
        elsif !in_code && (m = zeile.match(PUNKT))
          "#{m[1]}#{m[2]}.#{m[3]}#{m[4]}⟦N#{m[2].to_i}⟧#{m[5]}"
        else
          zeile
        end
      end.join("\n")
    end

    # Nach dem Rendern: start/value setzen, alle Marken entfernen (auch aus
    # eingerückten Codeblöcken, in die eine Marke geraten sein kann).
    def anwenden(html)
      return html unless html.include?("⟦N")
      doc = Nokogiri::HTML::DocumentFragment.parse(html)
      doc.css("ol").each do |ol|
        punkte  = ol.xpath("./li")
        nummern = punkte.map { |li| li.text.lstrip[/\A⟦N(\d+)⟧/, 1]&.to_i }
        next if nummern.compact.empty?
        if fortlaufend?(nummern)
          ol["start"] = nummern.first.to_s if nummern.first && nummern.first != 1
        else
          punkte.zip(nummern).each { |li, n| li["value"] = n.to_s if n }
        end
      end
      doc.xpath(".//text()").each do |t|
        t.content = t.content.gsub(MARKE, "") if t.content.include?("⟦N")
      end
      doc.to_html
    end

    # Fortlaufend ab der ersten Nummer, oder überall dieselbe („1. 1. 1.“).
    def fortlaufend?(nummern)
      return false if nummern.any?(&:nil?)
      nummern.uniq.size == 1 || nummern.each_cons(2).all? { |a, b| b == a + 1 }
    end
  end
end
