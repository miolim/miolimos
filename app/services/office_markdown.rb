# #2759 (Hans, 2026-12-06): Word-, Excel- und PowerPoint-Dateien in Markdown
# umwandeln — über Microsofts MarkItDown (Python, MIT), als externes
# Programm wie ocrmypdf (PdfOcr). Für PDFs nehmen wir es bewusst NICHT:
# Gemessen in #2759 liefert es bei Scans lautlos nichts, und Belege gehen
# weiter als PDF (Text + Bild) ans Modell.
#
# Setup auf der Box (einmalig):
#   python3 -m venv ~/.local/share/markitdown
#   ~/.local/share/markitdown/bin/pip install 'markitdown[docx,xlsx,xls,pptx]==0.1.10'
# Fehlt es, meldet `convert` das klar (Error), statt still leer zu liefern.
require "open3"

class OfficeMarkdown
  ENDUNGEN = %w[.docx .xlsx .xls .pptx].freeze
  TIMEOUT  = "120"
  # Eine riesige Tabelle soll keine 50-MB-KI erzeugen — lieber klar abbrechen.
  MAX_ZEICHEN = 2_000_000

  class Error < StandardError; end

  def self.office?(dateiname)
    ENDUNGEN.include?(File.extname(dateiname.to_s).downcase)
  end

  def self.programm
    kandidaten = [ENV["MARKITDOWN_BIN"].presence,
                  File.join(Dir.home, ".local/share/markitdown/bin/markitdown")].compact
    kandidaten.find { |p| File.executable?(p) } ||
      (system("which", "markitdown", out: File::NULL, err: File::NULL) ? "markitdown" : nil)
  end

  def self.available? = programm.present?

  # Markdown als String. Die Endung entscheidet bei MarkItDown über den
  # Konverter; Upload-Dateien tragen sie (SecureRandom-Präfix + Originalname).
  def self.convert(path)
    bin = programm or raise Error, "MarkItDown ist auf diesem Server nicht installiert (siehe app/services/office_markdown.rb)."
    out, err, status = Open3.capture3("timeout", TIMEOUT, bin, path.to_s)
    raise Error, "MarkItDown fehlgeschlagen (exit #{status.exitstatus}): #{err.to_s.lines.last.to_s.strip.truncate(300)}" unless status.success?
    md = out.to_s.dup.force_encoding(Encoding::UTF_8).scrub.strip
    raise Error, "MarkItDown lieferte keinen Text — ist die Datei leer?" if md.empty?
    raise Error, "Umgewandelt zu groß (#{md.length} Zeichen, Grenze #{MAX_ZEICHEN})." if md.length > MAX_ZEICHEN
    md
  end
end
