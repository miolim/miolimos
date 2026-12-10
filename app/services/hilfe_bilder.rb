# #2847 (aus immoOS #1738 übernommen; Hans dort): „Die Illustration würde ich
# gern im Hilfetext verwenden. Hilfetexte müsste dementsprechend auch Grafiken
# anzeigen können."
#
# Grafiken liegen wie die Texte im Repository — db/help/bilder/<name>.svg|png|…
# — und wandern damit von Instanz zu Instanz. Im Text: `:bild:<name>:`.
# Gibt es die Datei nicht, bleibt der Marker als Text stehen (ein Tippfehler
# soll sichtbar sein).
module HilfeBilder
  TYPEN = { ".svg" => "image/svg+xml", ".png" => "image/png", ".jpg" => "image/jpeg",
            ".jpeg" => "image/jpeg", ".webp" => "image/webp" }.freeze
  NAME_RE = /\A[a-z0-9_-]{1,60}\z/

  mattr_accessor :verzeichnis, default: Rails.root.join("db/help/bilder")

  # Die Datei zu einem Namen (ohne Endung) — nil, wenn es keine gibt.
  def self.datei(name)
    return nil unless name.to_s.match?(NAME_RE)

    TYPEN.each_key do |endung|
      pfad = verzeichnis.join("#{name}#{endung}")
      return pfad if pfad.file?
    end
    nil
  end

  # Zu einem Dateinamen mit Endung (aus der URL) — nur, was hier liegt.
  def self.datei_mit_endung(dateiname)
    name = File.basename(dateiname.to_s, ".*")
    endung = File.extname(dateiname.to_s).downcase
    return nil unless TYPEN.key?(endung) && name.match?(NAME_RE)

    pfad = verzeichnis.join("#{name}#{endung}")
    pfad.file? ? pfad : nil
  end

  def self.typ(pfad) = TYPEN.fetch(File.extname(pfad.to_s).downcase)

  # Der <title> eines SVG als Alternativtext.
  def self.titel(pfad)
    return nil unless File.extname(pfad.to_s) == ".svg"

    File.read(pfad)[%r{<title[^>]*>([^<]{1,200})</title>}, 1]&.strip
  end
end
