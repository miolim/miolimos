# #1660 (Hans): Token-Verbrauch der Agenten-Sitzungen — verdichtet je Tag,
# Projekt, Aufgabe und Modell. Befüllt wird das von AgentUsage::Import aus den
# Sitzungsprotokollen; angezeigt in Einstellungen → Token-Verbrauch.
#
# Warum überhaupt: Hans arbeitet mit einem Abo und wollte wissen, was eine
# tokenbasierte Abrechnung kosten würde. Gemessen 09/2026: der Löwenanteil
# entfällt nicht auf die Ausgabe, sondern aufs WIEDERLESEN des Kontexts —
# jede Antwort liest den ganzen bisherigen Verlauf erneut.
class AgentUsage < ApplicationRecord
  # Listenpreise in USD je Million Token, JE MODELL. Cache-Schreiben ist der
  # Satz für den 1-Stunden-Cache (den nutzt Claude Code; in unseren
  # Protokollen zu 100 %) = 2 × Eingabe; Cache-Lesen ist je Modell
  # verschieden (0,1 × bei den meisten, darunter bei den neueren).
  #
  # #2956 (Hans: „Stimmt die Berechnung noch? Warum ist Fable 0 $?"): Bis
  # dahin galten Sätze je FAMILIE — Opus mit den alten Opus-4-Preisen
  # (15/75), Haiku mit 1/5, Fable fehlte ganz. Opus 5.5 kostet aber 4/20 mit
  # Cache-Lesen zu 0,20: Die Übersicht lag rund sechsfach zu hoch, Fable
  # stand auf 0. Deshalb jetzt je Modell, das spezifischere Muster zuerst.
  # Quelle: Preisliste der Claude-API, Stand 12/2026.
  #
  # Die Sätze sind bewusst hier und nicht in der Datenbank: Sie ändern sich
  # selten, und eine Änderung soll nachvollziehbar im Code stehen. Über
  # ENV lässt sich jeder Satz überschreiben, ohne Deploy-Zwang
  # (Schlüssel: AGENT_USAGE_PREIS_<NAME>_<ART>, NAME wie unten, z.B. OPUS_5_5).
  PREISE_USD = [
    [/(fable|mythos)-5-2/,          "FABLE_5_2",  { ein: 8.0,  cache_schreiben: 16.0, cache_lesen: 0.20, aus: 40.0 }],
    [/(fable|mythos)-5-1/,          "FABLE_5_1",  { ein: 10.0, cache_schreiben: 20.0, cache_lesen: 0.25, aus: 50.0 }],
    [/(fable|mythos)-5(?!-\d)/,     "FABLE_5",    { ein: 10.0, cache_schreiben: 20.0, cache_lesen: 1.00, aus: 50.0 }],
    [/opus-5-5/,                    "OPUS_5_5",   { ein: 4.0,  cache_schreiben: 8.0,  cache_lesen: 0.20, aus: 20.0 }],
    [/opus-(5(?!-\d)|4-[5-8])/,     "OPUS_5",     { ein: 5.0,  cache_schreiben: 10.0, cache_lesen: 0.50, aus: 25.0 }],
    [/opus/,                        "OPUS",       { ein: 15.0, cache_schreiben: 30.0, cache_lesen: 1.50, aus: 75.0 }],
    [/sonnet-5-5/,                  "SONNET_5_5", { ein: 2.0,  cache_schreiben: 4.0,  cache_lesen: 0.10, aus: 10.0 }],
    [/sonnet-5(?!-\d)/,             "SONNET_5",   { ein: 2.0,  cache_schreiben: 4.0,  cache_lesen: 0.20, aus: 10.0 }],
    [/sonnet/,                      "SONNET",     { ein: 3.0,  cache_schreiben: 6.0,  cache_lesen: 0.30, aus: 15.0 }],
    [/haiku-5-5/,                   "HAIKU_5_5",  { ein: 0.10, cache_schreiben: 0.20, cache_lesen: 0.01, aus: 0.50 }],
    [/haiku/,                       "HAIKU",      { ein: 1.0,  cache_schreiben: 2.0,  cache_lesen: 0.10, aus: 5.0 }]
  ].freeze

  UNBEKANNT = { ein: 0.0, cache_schreiben: 0.0, cache_lesen: 0.0, aus: 0.0 }.freeze

  ARTEN = %i[ein cache_schreiben cache_lesen aus].freeze

  validates :tag, :projekt, :model, presence: true

  scope :seit, ->(datum) { where("tag >= ?", datum) }

  def self.preis_eintrag(model) = PREISE_USD.find { |re, _, _| model.to_s.match?(re) }

  # #2956: Kennt die Tabelle dieses Modell? Sonst zeigt die Übersicht „—“
  # statt 0 $ — eine Null sah aus wie „kostet nichts“.
  def self.preis_bekannt?(model) = !preis_eintrag(model).nil?

  def self.preise_fuer(model)
    _, name, saetze = preis_eintrag(model)
    return UNBEKANNT unless saetze
    saetze.to_h do |art, wert|
      [art, ENV.fetch("AGENT_USAGE_PREIS_#{name}_#{art.to_s.upcase}", wert).to_f]
    end
  end

  def self.usd_eur_rate = Llm::ChatClient::USD_EUR_RATE

  # Kosten je Token-Art für eine Menge Zeilen (oder eine einzelne).
  # Rückgabe: { ein:, cache_schreiben:, cache_lesen:, aus:, gesamt: } in USD.
  def self.kosten_usd(zeilen)
    Array(zeilen).each_with_object(Hash.new(0.0)) do |z, summe|
      p = preise_fuer(z.model)
      summe[:ein]             += z.input_tokens          * p[:ein]             / 1_000_000.0
      summe[:cache_schreiben] += z.cache_creation_tokens * p[:cache_schreiben] / 1_000_000.0
      summe[:cache_lesen]     += z.cache_read_tokens     * p[:cache_lesen]     / 1_000_000.0
      summe[:aus]             += z.output_tokens         * p[:aus]             / 1_000_000.0
      summe[:gesamt]          = summe[:ein] + summe[:cache_schreiben] + summe[:cache_lesen] + summe[:aus]
    end
  end

  # Tokensummen + Kosten für eine Menge Zeilen — die Bausteine jeder
  # Tabellenzeile in der Übersicht.
  def self.summe(zeilen)
    zeilen = Array(zeilen)
    {
      antworten:       zeilen.sum(&:antworten),
      ein:             zeilen.sum(&:input_tokens),
      cache_schreiben: zeilen.sum(&:cache_creation_tokens),
      cache_lesen:     zeilen.sum(&:cache_read_tokens),
      aus:             zeilen.sum(&:output_tokens),
      kosten:          kosten_usd(zeilen)
    }
  end

  def kosten_usd = self.class.kosten_usd([self])[:gesamt]
  def kosten_eur = kosten_usd * self.class.usd_eur_rate
end
