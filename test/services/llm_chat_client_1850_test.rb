require "test_helper"
# Wie in internetmarke_client_test.rb: plain webmock, scharf nur zwischen
# setup und teardown — webmock/minitest schaltet disable_net_connect!
# prozessweit, und andere Tests brauchen echtes localhost-HTTP.
require "webmock"

# #1850 (aus immoOS #1826): Die Antwort wurde aus `content[0]` gelesen. Neuere
# Modelle schicken davor einen `thinking`-Block — dann war content[0] kein
# Text, und der Aufrufer bekam stillschweigend einen leeren String zurück.
# Kein Fehler, keine Meldung, nur nichts.
class LlmChatClient1850Test < ActiveSupport::TestCase
  include WebMock::API

  URL = "https://api.anthropic.com/v1/messages".freeze

  setup do
    WebMock.enable!
    WebMock.disable_net_connect!
    @alter_key = ENV["ANTHROPIC_API_KEY"]
    ENV["ANTHROPIC_API_KEY"] = "test-key"
  end

  teardown do
    WebMock.reset!
    WebMock.allow_net_connect!
    WebMock.disable!
    ENV["ANTHROPIC_API_KEY"] = @alter_key
  end

  def antworte_mit(content)
    stub_request(:post, URL).to_return(
      status: 200,
      body: { "content" => content,
              "usage" => { "input_tokens" => 1, "output_tokens" => 1 } }.to_json,
      headers: { "Content-Type" => "application/json" })
  end

  def frage = Llm::ChatClient.complete(prompt: "Hallo", model: "anthropic:test-modell")

  test "ein vorangestellter thinking-Block verdeckt die Antwort nicht mehr" do
    antworte_mit([ { "type" => "thinking", "thinking" => "erst überlegen" },
                   { "type" => "text", "text" => "Die Antwort" } ])
    assert_equal "Die Antwort", frage
  end

  test "eine Antwort ohne thinking-Block kommt unveraendert" do
    antworte_mit([ { "type" => "text", "text" => "Nur Text" } ])
    assert_equal "Nur Text", frage
  end

  test "ganz ohne Text-Block bleibt es beim leeren String" do
    antworte_mit([ { "type" => "thinking", "thinking" => "nur Gedanken" } ])
    assert_equal "", frage
  end

  # #1850: ein Bild geht als image-Block mit, derselbe Weg wie beim PDF.
  test "ein Bild wird als image-Block vor dem Text geschickt" do
    antworte_mit([ { "type" => "text", "text" => "gelesen" } ])
    gesehen = nil
    stub_request(:post, URL).with { |req| gesehen = JSON.parse(req.body); true }
      .to_return(status: 200,
                 body: { "content" => [ { "type" => "text", "text" => "gelesen" } ],
                         "usage" => { "input_tokens" => 1, "output_tokens" => 1 } }.to_json,
                 headers: { "Content-Type" => "application/json" })

    Llm::ChatClient.complete(prompt: "Was steht da?", model: "anthropic:test-modell",
                             image_bytes: "BILDBYTES", image_type: "image/png")

    inhalt = gesehen.dig("messages", 0, "content")
    assert_equal "image", inhalt.first["type"], "das Bild steht vor dem Text"
    assert_equal "image/png", inhalt.first.dig("source", "media_type")
    assert_equal "text", inhalt.last["type"]
  end
end
