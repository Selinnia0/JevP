# frozen_string_literal: true

module Yenilik
  # Jev'in bir `choice` sorusuna verdiği yanıtı saran değer nesnesi.
  #
  # status:
  #   :answered   — geçerli bir olasılık dağılımı geldi
  #   :unanswered — refusal, eksik anahtar, beklenmeyen tip ya da katalog dışı seçenek
  Decision = Data.define(:choice, :probabilities, :confidence, :latency_ms, :status, :reason, :cost) do
    # API'den gelen String anahtarlı yanıtı Symbol anahtarlı değere çevirir.
    # String → Symbol dönüşümü yalnızca burada yapılır.
    #
    # answer  : body["answers"][soru_anahtarı] (Hash ya da nil)
    # allowed : bu adımda gösterilen seçeneklerin Symbol anahtarları
    def self.from_api(answer, allowed:, latency_ms:, cost: nil)
      return unanswered("yanıtta bu sorunun anahtarı yok", latency_ms, cost) unless answer.is_a?(Hash)

      type = answer["type"]
      return unanswered("sağlayıcı yanıtlamayı reddetti (refusal)", latency_ms, cost) if type == "refusal"
      return unanswered("beklenmeyen yanıt tipi: #{type.inspect}", latency_ms, cost) unless type == "choice"

      raw_probabilities = answer["probabilities"]
      probabilities = raw_probabilities.is_a?(Hash) ? raw_probabilities.transform_keys(&:to_sym) : nil
      confidence = answer["confidence"]
      raw_choice = answer["choice"]
      choice = raw_choice.is_a?(String) ? raw_choice.to_sym : nil

      unless probabilities.is_a?(Hash) && probabilities.values.all?(Numeric) && confidence.is_a?(Numeric)
        return unanswered("olasılık dağılımı ya da confidence eksik", latency_ms, cost)
      end

      unknown = probabilities.keys - allowed
      unknown << choice unless allowed.include?(choice)
      return unanswered("katalog dışı seçenek: #{unknown.uniq.join(', ')}", latency_ms, cost) unless unknown.empty?

      new(choice:, probabilities: probabilities.freeze, confidence:, latency_ms:,
          status: :answered, reason: nil, cost:)
    end

    def self.unanswered(reason, latency_ms, cost)
      new(choice: nil, probabilities: {}.freeze, confidence: nil, latency_ms:,
          status: :unanswered, reason:, cost:)
    end

    def answered?
      status == :answered
    end

    # Olasılığa göre azalan sıra. Anahtar sırası çağrıdan çağrıya değişebileceği
    # için sıraya güvenilmez; eşitlikte modelin kendi seçimi öne alınır, sonra isim.
    def ranked
      probabilities.sort_by { |key, p| [-p, key == choice ? 0 : 1, key.to_s] }
    end

    def probability(key)
      probabilities.fetch(key, 0.0)
    end
  end
end
