# #2742 (Hans): „In dieser Antwort wird die Tabelle nicht korrekt formatiert.
# Ist das ein generelles Problem?" — Ja: Redcarpet erkennt eine Tabelle nur,
# wenn ihr eine Leerzeile vorausgeht. Schreibt man (wie in GitHub üblich)
#
#   **Begriffe**
#   | Begriff | Bedeutung |
#   |---|---|
#
# landet die ganze Tabelle als Text im Absatz davor. Agenten schreiben das
# ständig so. Fix wie bei Listen und Trennlinien (#500): die Leerzeile vor dem
# Rendern einfügen.
#
# Die Erkennung steht NUR hier — KnowledgeBlockAnchor braucht dieselbe Regel,
# sonst zählt er Absatz + Tabelle als einen Block, der Render aber als zwei,
# und jeder Anker danach verrutscht (#341).
class KnowledgeMarkdown
  module TabellenVorlauf
    # Trennzeile: |---|:--:|, auch ohne Rand-Striche (--- | ---).
    TRENNZEILE = /\A\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)+\|?\s*\z|\A\s*\|\s*:?-+:?\s*\|\s*\z/

    module_function

    # Beginnt in Zeile i eine Tabelle? Kopfzeile mit `|`, darunter die Trennzeile.
    def beginnt_tabelle?(lines, i)
      kopf = lines[i].to_s
      kopf.include?("|") && !kopf.strip.empty? && lines[i + 1].to_s.strip.match?(TRENNZEILE)
    end

    # Leerzeile vor jede Tabelle, die direkt an Text anschließt. Code-Fences
    # bleiben unangetastet.
    def leerzeile_davor(md)
      lines = md.to_s.lines
      out = []
      in_code = false
      lines.each_with_index do |line, i|
        stripped = line.strip
        if stripped.start_with?("```") || stripped.start_with?("~~~")
          in_code = !in_code
        elsif !in_code && i.positive? && !lines[i - 1].strip.empty? &&
              !lines[i - 1].include?("|") && beginnt_tabelle?(lines, i)
          out << "\n"
        end
        out << line
      end
      out.join
    end
  end
end
