# frozen_string_literal: true

module Yenilik
  # Saf fonksiyon: (decision, kullanıcı seçimi) → puan, ceza, durum.
  #
  #   Kullanıcı = modelin 1. seçimi → round(100 × p_kullanıcı), ceza 0
  #   Kullanıcı = modelin 2. seçimi → round(100 × p_kullanıcı), ceza 2
  #   Kullanıcı = 3. ya da aşağısı  → round(100 × p_kullanıcı), ceza 5
  #   Fail-closed (model none / düşük güven / yanıtlanmadı) → puanlanmaz
  module Scorer
    # Bizim seçimimiz; TypeSafe'in önerisi değil. Etiketli örneklerle ayarlanmalı.
    CONFIDENCE_THRESHOLD = 0.5

    PENALTIES = { 1 => 0, 2 => 2 }.freeze
    DEFAULT_PENALTY = 5

    Result = Data.define(:status, :points, :penalty, :rank) do
      def scored?
        status == :scored
      end
    end

    BADGES = [
      [0..0, "Altshuller'in Çırağı"],
      [1..4, "Kalfa"],
      [5.., "Tekrar Dene"]
    ].freeze

    module_function

    def score(decision, user_choice)
      return not_scored(:unanswered) unless decision.answered?
      return not_scored(:model_none) if decision.choice == :none
      return not_scored(:low_confidence) if decision.confidence < CONFIDENCE_THRESHOLD

      index = decision.ranked.index { |key, _| key == user_choice }
      rank = index ? index + 1 : decision.ranked.size + 1
      Result.new(
        status: :scored,
        points: (100 * decision.probability(user_choice)).round,
        penalty: PENALTIES.fetch(rank, DEFAULT_PENALTY),
        rank:
      )
    end

    def not_scored(status)
      Result.new(status:, points: 0, penalty: 0, rank: nil)
    end

    # Rozet toplam cezaya göre verilir. Hiç puanlanan adım yoksa rozet verilmez.
    def badge(results)
      return "Rozet yok (puanlanan adım olmadı)" if results.none?(&:scored?)

      penalty = results.sum(&:penalty)
      BADGES.find { |range, _| range.cover?(penalty) }.last
    end
  end
end
