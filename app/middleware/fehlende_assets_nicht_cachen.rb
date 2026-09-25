# #1720 (aus immoOS #1718 übernommen; Hans dort: „Wenn das so ist und es keine
# ungewünschten Nebeneffekte hat, bitte als eigene Aufgabe, ja."): Fehlende
# Programmdateien dürfen nicht im Browser hängen bleiben.
#
# Die App schickt bei einem 404 keinen Cache-Header. Cloudflare setzt dann seine
# „Browser Cache TTL" ein — vier Stunden. Fehlt eine Datei unter /assets/ auch
# nur kurz (während eines Deploys, oder wie bei #1713), merkt sich der Browser
# das 404 so lange, obwohl die Datei längst wieder da ist. Im Fork fehlten so
# an einem Tag elf Controller im Browser, darunter der Stapel.
#
# Nur 404 unter /assets/: Vorhandene Dateien behalten ihr langes Caching (der
# Name trägt den Inhalts-Fingerabdruck), alle anderen Antworten bleiben, wie
# sie sind. Außen um alles gelegt, damit auch das 404 aus dem Routing (die
# Datei liegt nicht in public/) den Header bekommt.
class FehlendeAssetsNichtCachen
  def initialize(app)
    @app = app
  end

  def call(env)
    status, headers, body = @app.call(env)
    if status.to_i == 404 && env["PATH_INFO"].to_s.start_with?("/assets/")
      headers["cache-control"] = "no-store"
    end
    [ status, headers, body ]
  end
end
