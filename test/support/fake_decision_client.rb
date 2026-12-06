# frozen_string_literal: true

# Yalnızca testlerde kullanılır. Adım anahtarına göre önceden kaydedilmiş
# API yanıtlarını (String anahtarlı Hash) Decision'a çevirir.
class FakeDecisionClient
  attr_reader :calls

  def initialize(answers, latency_ms: 120)
    @answers = answers
    @latency_ms = latency_ms
    @calls = []
  end

  def decide(key:, state:, instructions:, options:)
    @calls << { key:, state:, instructions:, options: options.keys }
    Yenilik::Decision.from_api(@answers[key], allowed: options.keys, latency_ms: @latency_ms, cost: 0.00002)
  end
end
