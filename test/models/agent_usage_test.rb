require "test_helper"

# #1660: Kostenrechnung über den verdichteten Zeilen. Die Sätze sind
# Listenpreise je Modell (#2956, vorher je Familie); Cache-Schreiben zum
# 1-Stunden-Satz, weil Claude Code genau den nutzt.
class AgentUsageTest < ActiveSupport::TestCase
  def zeile(model: "claude-opus-5", ein: 0, cache_neu: 0, cache_gelesen: 0, aus: 0)
    AgentUsage.new(tag: Date.current, projekt: "-home-hans", model: model, antworten: 1,
                   input_tokens: ein, cache_creation_tokens: cache_neu,
                   cache_read_tokens: cache_gelesen, output_tokens: aus)
  end

  test "Kosten je Token-Art nach den Saetzen des Modells" do
    z = zeile(ein: 1_000_000, cache_neu: 1_000_000, cache_gelesen: 1_000_000, aus: 1_000_000)
    k = AgentUsage.kosten_usd([z])

    assert_in_delta 5.0, k[:ein], 0.001
    assert_in_delta 10.0, k[:cache_schreiben], 0.001
    assert_in_delta 0.50, k[:cache_lesen], 0.001
    assert_in_delta 25.0, k[:aus], 0.001
    assert_in_delta 40.5, k[:gesamt], 0.001
  end

  # #2956: je Modell, nicht je Familie — das spezifischere Muster gewinnt.
  # Werte: [Eingabe, Cache schreiben (1 h), Cache lesen, Ausgabe] je Mio. Token.
  {
    "claude-opus-5-5"  => [4.0,  8.0,  0.20, 20.0],
    "claude-opus-5"    => [5.0,  10.0, 0.50, 25.0],
    "claude-opus-4-1"  => [15.0, 30.0, 1.50, 75.0],
    "claude-fable-5-2" => [8.0,  16.0, 0.20, 40.0],
    "claude-fable-5-1" => [10.0, 20.0, 0.25, 50.0],
    "claude-fable-5"   => [10.0, 20.0, 1.00, 50.0],
    "claude-sonnet-5-5" => [2.0, 4.0,  0.10, 10.0],
    "claude-haiku-5-5" => [0.10, 0.20, 0.01, 0.50],
    "claude-haiku-4-5" => [1.0,  2.0,  0.10, 5.0]
  }.each do |model, (ein, schreiben, lesen, aus)|
    test "Listenpreis #{model}" do
      p = AgentUsage.preise_fuer(model)
      assert_equal [ein, schreiben, lesen, aus], p.values_at(:ein, :cache_schreiben, :cache_lesen, :aus)
      assert AgentUsage.preis_bekannt?(model)
    end
  end

  test "unbekanntes Modell kostet nichts, statt zu raten, und gilt als unbekannt" do
    k = AgentUsage.kosten_usd([zeile(model: "irgendwas-neues", aus: 1_000_000)])
    assert_in_delta 0.0, k[:gesamt], 0.001
    assert_not AgentUsage.preis_bekannt?("irgendwas-neues")
    assert_not AgentUsage.preis_bekannt?("<synthetic>")
  end

  test "Saetze lassen sich per Umgebungsvariable ueberschreiben" do
    alt = ENV["AGENT_USAGE_PREIS_OPUS_5_AUS"]
    ENV["AGENT_USAGE_PREIS_OPUS_5_AUS"] = "60"
    assert_in_delta 60.0, AgentUsage.preise_fuer("claude-opus-5")[:aus], 0.001
    assert_in_delta 20.0, AgentUsage.preise_fuer("claude-opus-5-5")[:aus], 0.001, "Opus 5.5 bleibt unberührt"
    assert_in_delta 60.0, AgentUsage.kosten_usd([zeile(aus: 1_000_000)])[:gesamt], 0.001
  ensure
    alt.nil? ? ENV.delete("AGENT_USAGE_PREIS_OPUS_5_AUS") : ENV["AGENT_USAGE_PREIS_OPUS_5_AUS"] = alt
  end

  test "summe zaehlt Tokens und Kosten ueber mehrere Zeilen" do
    s = AgentUsage.summe([zeile(cache_gelesen: 1_000_000, aus: 100_000),
                          zeile(model: "claude-haiku-4-5", cache_gelesen: 2_000_000)])

    assert_equal 2, s[:antworten]
    assert_equal 3_000_000, s[:cache_lesen]
    assert_equal 100_000, s[:aus]
    # Opus 5: 0,50 (Cache) + 2,50 (Ausgabe) · Haiku 4.5: 0,20 (Cache)
    assert_in_delta 3.20, s[:kosten][:gesamt], 0.001
  end
end
