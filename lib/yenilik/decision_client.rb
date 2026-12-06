# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"
require_relative "decision"

module Yenilik
  # OpenRouter Decisions API istemcisi. URL ve model kimliği yalnızca burada tanımlıdır.
  # Endpoint `alpha` yolunda olduğu için değişebilir; model sürümü sabitlenmiştir.
  class DecisionClient
    ENDPOINT = URI("https://openrouter.ai/api/alpha/decisions").freeze
    MODEL = "typesafe/jev-1.13"

    class Error < StandardError; end

    HTTP_ERRORS = {
      400 => "İstek geçersiz (400). Soru şeması API tarafından reddedildi.",
      401 => "API anahtarı geçersiz ya da eksik (401). OPENROUTER_API_KEY değerini kontrol et.",
      402 => "OpenRouter hesabında yeterli kredi yok (402). Hesaba kredi yükleyip tekrar dene.",
      403 => "Bu anahtarın bu modele erişim izni yok (403).",
      404 => "Endpoint ya da model bulunamadı (404). Alpha API yolu değişmiş olabilir.",
      413 => "İstek çok büyük (413). Niyet metnini kısalt.",
      429 => "Hız sınırı aşıldı (429). Biraz bekleyip tekrar dene.",
      500 => "OpenRouter sunucu hatası (500).",
      502 => "Model sağlayıcısında hata (502).",
      503 => "Servis geçici olarak kullanılamıyor (503).",
      524 => "Ağ geçidinde zaman aşımı (524).",
      529 => "Model sağlayıcısı aşırı yüklü (529)."
    }.freeze

    NETWORK_ERRORS = [
      SocketError, Timeout::Error, IOError, SystemCallError, OpenSSL::SSL::SSLError
    ].freeze

    # Gerçek HTTP taşıyıcısı. Testlerde aynı `post` arayüzüne sahip sahte nesne verilir.
    class NetHttpTransport
      Response = Data.define(:code, :body)

      def initialize(open_timeout: 5, read_timeout: 20)
        @open_timeout = open_timeout
        @read_timeout = read_timeout
      end

      def post(uri, body, headers)
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                            open_timeout: @open_timeout, read_timeout: @read_timeout) do |http|
          response = http.post(uri.path, body, headers)
          Response.new(code: response.code.to_i, body: response.body.to_s)
        end
      end
    end

    def initialize(api_key:, http: NetHttpTransport.new, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) })
      raise ArgumentError, "api_key boş olamaz" if api_key.to_s.strip.empty?

      @api_key = api_key
      @http = http
      @clock = clock
    end

    # Tek bir `choice` sorusu gönderir ve Decision döndürür.
    # options: Symbol → Catalog::Entry (none dahil)
    def decide(key:, state:, instructions:, options:)
      payload = build_payload(key:, state:, instructions:, options:)
      response, latency_ms = timed { @http.post(ENDPOINT, JSON.generate(payload), headers) }
      body = parse(response)
      answer = body.fetch("answers").then { |answers| answers.is_a?(Hash) ? answers[key.to_s] : nil }
      usage = body["usage"]
      cost = usage.is_a?(Hash) ? usage["cost"] : nil
      Decision.from_api(answer, allowed: options.keys, latency_ms:, cost:)
    rescue KeyError
      raise Error, "Decisions API beklenmeyen bir yanıt döndürdü (answers alanı yok)."
    rescue *NETWORK_ERRORS => e
      raise Error, "Decisions API'ye ulaşılamadı: #{e.class}: #{e.message}"
    end

    def build_payload(key:, state:, instructions:, options:)
      {
        "model" => MODEL,
        "state" => state,
        "questions" => {
          key.to_s => {
            "type" => "choice",
            "instructions" => instructions,
            "criteria" => options.to_h { |option_key, entry| [option_key.to_s, entry.name] }
          }
        }
      }
    end

    private

    def headers
      { "Authorization" => "Bearer #{@api_key}", "Content-Type" => "application/json" }
    end

    # Süre yalnızca HTTP isteğinin etrafında ölçülür (uçtan uca: ağ + model).
    def timed
      started = @clock.call
      result = yield
      [result, @clock.call - started]
    end

    def parse(response)
      code = response.code.to_i
      raise Error, http_error_message(code, response.body) unless (200..299).cover?(code)

      body = JSON.parse(response.body)
      raise Error, "Decisions API yanıtı bir JSON nesnesi değil." unless body.is_a?(Hash)

      body
    rescue JSON::ParserError
      raise Error, "Decisions API yanıtı JSON olarak çözülemedi."
    end

    def http_error_message(code, body)
      base = HTTP_ERRORS.fetch(code) { "Decisions API beklenmeyen HTTP durumu döndürdü (#{code})." }
      detail = begin
        JSON.parse(body.to_s).dig("error", "message")
      rescue JSON::ParserError, TypeError, NoMethodError
        nil
      end
      detail ? "#{base} Ayrıntı: #{detail}" : base
    end
  end
end
