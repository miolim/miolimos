require "net/http"
require "json"
require "uri"
require "base64"

module Llm
  # Schmaler Chat-Completion-Client. Auto-Detection:
  #   1. ANTHROPIC_API_KEY gesetzt → Anthropic-Client (Claude)
  #   2. sonst raise UnavailableError
  #
  # Nutzung:
  #   resp = Llm::ChatClient.complete(
  #     prompt: "Fasse diesen Text zusammen: …",
  #     model:  "anthropic:claude-haiku-4-5"  # optional Override
  #   )
  #
  # #1546: Der lokale Ollama-Zweig ist entfallen — der Dienst ist von der
  # Maschine genommen; Anthropic war ohnehin der einzige benutzte Weg.
  module ChatClient
    class UnavailableError < StandardError; end

    DEFAULT_ANTHROPIC_MODEL = ENV.fetch("ANTHROPIC_MODEL", "claude-haiku-4-5")

    # #628 W0: Preise (USD pro 1M Tokens, [input, output]) für die
    # Kosten-Spalte an LlmActivity. Regex-Match auf den Modellnamen;
    # unbekanntes Modell → Tokens ja, Kosten nil (ehrlicher als raten).
    PRICES_USD_PER_MTOK = {
      /haiku-4/  => [1.0, 5.0],
      /haiku-3/  => [0.8, 4.0],
      /sonnet-4/ => [3.0, 15.0],
      /opus-4/   => [5.0, 25.0],
    }.freeze
    USD_EUR_RATE = ENV.fetch("USD_EUR_RATE", "0.86").to_f

    # #628 W0: Tokens + Kosten aus der Anthropic-Usage-Antwort direkt an
    # die LlmActivity schreiben (mark_succeeded! lässt vorhandene Werte
    # stehen). Fehler hier dürfen den eigentlichen Call nie reißen.
    def self.record_usage(activity, model, usage)
      return unless activity.respond_to?(:update!) && usage.is_a?(Hash)
      input  = usage["input_tokens"].to_i
      output = usage["output_tokens"].to_i
      _, prices = PRICES_USD_PER_MTOK.find { |re, _| model.to_s.match?(re) }
      cost = prices && (((input * prices[0]) + (output * prices[1])) / 1_000_000.0 * USD_EUR_RATE)
      activity.update!(input_tokens: input, output_tokens: output,
                       cost_eur: cost&.round(6))
    rescue => e
      Rails.logger.warn("ChatClient.record_usage fehlgeschlagen: #{e.class} #{e.message}")
    end

    def self.anthropic_api_key
      ENV["ANTHROPIC_API_KEY"].presence ||
        Rails.application.credentials.dig(:anthropic, :api_key).presence
    end

    # #628 W0: optionales `activity:` (LlmActivity) — der Anthropic-Pfad
    # schreibt input/output_tokens + cost_eur daran.
    # #934: optional `pdf_bytes:` (PDF als document-Block mitschicken) und
    # `schema:` (JSON-Schema; erzwingt schema-valides JSON via Structured
    # Outputs).
    def self.complete(prompt:, model: nil, system: nil, max_tokens: 2048, activity: nil,
                      pdf_bytes: nil, schema: nil, image_bytes: nil, image_type: "image/jpeg")
      provider, model_name = parse_model(model)
      provider ||= detect_provider
      raise UnavailableError, "Kein LLM-Client verfügbar (ANTHROPIC_API_KEY fehlt)" unless provider
      raise UnavailableError, "Unbekannter LLM-Anbieter: #{provider}" unless provider == :anthropic

      Anthropic.new.complete(prompt: prompt, model: model_name || DEFAULT_ANTHROPIC_MODEL,
                             system: system, max_tokens: max_tokens, activity: activity,
                             pdf_bytes: pdf_bytes, schema: schema,
                             image_bytes: image_bytes, image_type: image_type)
    end

    def self.parse_model(model)
      return [nil, nil] if model.blank?
      provider, name = model.split(":", 2)
      [provider&.to_sym, name]
    end

    def self.detect_provider
      :anthropic if anthropic_api_key.present?
    end

    # ─── Anthropic ───────────────────────────────────────────────────────
    class Anthropic
      def initialize(api_key: ChatClient.anthropic_api_key)
        @api_key = api_key
        raise UnavailableError, "ANTHROPIC_API_KEY nicht gesetzt (auch nicht in credentials[:anthropic][:api_key])" if @api_key.blank?
      end

      def complete(prompt:, model:, system: nil, max_tokens: 2048, activity: nil,
                   pdf_bytes: nil, schema: nil, image_bytes: nil, image_type: "image/jpeg")
        uri = URI("https://api.anthropic.com/v1/messages")
        # #934: PDF als document-Block VOR dem Text (Anthropic-Konvention);
        # Base64 ohne Zeilenumbrüche. Claude liest Text UND Bild — auch
        # reine Scans ohne Textlayer.
        content =
          if pdf_bytes
            [{ type: "document",
               source: { type: "base64", media_type: "application/pdf",
                         data: Base64.strict_encode64(pdf_bytes) } },
             { type: "text", text: prompt }]
          elsif image_bytes
            # #1850 (aus immoOS #1826): ein Bild als image-Block, ebenfalls vor
            # dem Text — derselbe Weg wie beim PDF.
            [{ type: "image",
               source: { type: "base64", media_type: image_type,
                         data: Base64.strict_encode64(image_bytes) } },
             { type: "text", text: prompt }]
          else
            prompt
          end
        body = {
          model: model,
          max_tokens: max_tokens,
          messages: [{ role: "user", content: content }]
        }
        body[:system] = system if system.present?
        # #934: Structured Outputs — erzwingt schema-valides JSON.
        body[:output_config] = { format: { type: "json_schema", schema: schema } } if schema

        # #614: 120s rissen bei der Transkript-Strukturierung (40-85k chars
        # Input, bis 16k Output-Tokens) regelmäßig — Net::ReadTimeout.
        # 600s wie beim lokalen Pfad; die Aufrufer tracken via LlmActivity.
        Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 600, open_timeout: 5) do |http|
          req = Net::HTTP::Post.new(uri.path,
                                     "Content-Type"      => "application/json",
                                     "x-api-key"          => @api_key,
                                     "anthropic-version"  => "2023-06-01")
          req.body = body.to_json
          res = http.request(req)
          raise UnavailableError, "Anthropic HTTP #{res.code}: #{res.body.to_s.truncate(200)}" unless res.is_a?(Net::HTTPSuccess)
          data = JSON.parse(res.body)
          # #628 W0: Usage (Tokens + Kosten) an die LlmActivity heften.
          ChatClient.record_usage(activity, model, data["usage"]) if activity
          # #1850 (aus immoOS #1826): Neuere Modelle schicken vor der Antwort
          # einen thinking-Block — `content[0]` war dann leer und der Aufrufer
          # bekam stillschweigend einen leeren String. Der erste TEXT-Block zählt.
          Array(data["content"]).find { |c| c["type"] == "text" }&.dig("text").to_s
        end
      end
    end
  end
end
