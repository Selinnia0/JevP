# frozen_string_literal: true

require_relative "scorer"

module Yenilik
  # Bir seçim adımının sonucu: seçenekler, kullanıcının seçimi, modelin kararı ve puan.
  StepResult = Data.define(:key, :title, :options, :user_choice, :decision, :score)

  # Bir adım: modeli arka planda başlat, kullanıcıya sor, ikisini eşleştir.
  # Model, kullanıcı seçim yaparken eşzamanlı çalışır; cevabı yalnızca karnede açılır.
  class StepRunner
    def initialize(client:, prompter:)
      @client = client
      @prompter = prompter
    end

    def run(key:, title:, state:, instructions:, options:)
      model = Thread.new do
        Thread.current.report_on_exception = false
        @client.decide(key:, state:, instructions:, options:)
      end

      user_choice = begin
        @prompter.choose(title, options)
      rescue StandardError, Interrupt
        model.kill
        raise
      end

      decision = model.value # model hatası burada ana thread'e yükselir
      @prompter.latency_notice(decision.latency_ms)
      StepResult.new(key:, title:, options:, user_choice:, decision:,
                     score: Scorer.score(decision, user_choice))
    end
  end
end
