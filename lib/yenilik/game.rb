# frozen_string_literal: true

require_relative "catalog"
require_relative "decision_client"
require_relative "palette"
require_relative "prompter"
require_relative "report_card"
require_relative "scorer"
require_relative "step_runner"

module Yenilik
  # Tur döngüsü: Niyet → Problem → Çelişki → TRIZ Çözüm → Karne, çoklu tur.
  class Game
    Round = Data.define(:number, :intent, :steps, :closed_reason)

    INSTRUCTIONS = {
      problem: "Bu niyette iyileştirilmesi gereken asıl yazılım mühendisliği problemi hangisi? " \
               "Seçeneklerin hiçbiri uymuyorsa 'none' seç.",
      contradiction: "Seçilen problemi iyileştirmeye çalışırken hangi parametre bozulur " \
                     "(TRIZ teknik çelişkisi)? Hiçbiri uymuyorsa 'none' seç.",
      solution: "Bu teknik çelişkiyi en iyi hangi çözüm giderir? Hiçbiri çözmüyorsa 'none' seç."
    }.freeze

    def initialize(client:, input:, output:, color: false)
      @output = output
      palette = Palette.new(enabled: color)
      @c = palette
      @prompter = Prompter.new(input:, output:, palette:)
      @runner = StepRunner.new(client:, prompter: @prompter)
      @report_card = ReportCard.new(output:, palette:)
      @rounds = []
    end

    # Çıkış kodu döndürür: 0 normal, 1 API/ağ hatası.
    def run
      banner
      loop do
        round = play_round(@rounds.size + 1)
        @rounds << round
        @report_card.render(round, session_latencies:)
        break unless @prompter.yes?("\nYeni tur?")
      end
      session_summary
      0
    rescue InputClosed
      @prompter.say("\nGirdi kapandı, çıkılıyor.")
      session_summary
      0
    rescue DecisionClient::Error => e
      @prompter.say(@c.red("\nHata: #{e.message}"))
      @prompter.say("Program durduruldu. Rastgele ya da sabit bir cevaba düşülmedi (fail-closed).")
      1
    end

    def play_round(number)
      @prompter.say(@c.bold("\n━━━ Tur #{number} ━━━"))
      intent = @prompter.ask_text("Adım 1 · Niyet (ör. \"Uygulamam çok yavaş\")")
      steps = []

      problem = run_step(steps, :problem, "Adım 2 · Problem", Catalog.problem_options,
                         "Kullanıcı niyeti: #{intent}")
      if problem == :none
        return close(number, intent, steps, "Problem kümesinde yok, yeni niyet gir. Tur kapandı.")
      end

      problem_name = Catalog::PROBLEMS.fetch(problem).name
      contradiction = run_step(steps, :contradiction, "Adım 3a · Çelişki", Catalog.contradiction_options(problem),
                               "Kullanıcı niyeti: #{intent}\nİyileştirilecek problem: #{problem_name}")
      if contradiction == :none
        return close(number, intent, steps,
                     "Bu problem için listede uygun çelişki yok; matris hücresi seçilemedi. Tur kapandı.")
      end

      contradiction_name = Catalog::CONTRADICTIONS.fetch(contradiction).name
      run_step(steps, :solution, "Adım 3b · Çözüm", Catalog.solution_options(problem, contradiction),
               "Kullanıcı niyeti: #{intent}\nİyileştirilecek problem: #{problem_name}\n" \
               "Bozulan parametre (çelişki): #{contradiction_name}")

      Round.new(number:, intent:, steps:, closed_reason: nil)
    end

    private

    def run_step(steps, key, title, options, state)
      result = @runner.run(key:, title:, state:, instructions: INSTRUCTIONS.fetch(key), options:)
      steps << result
      result.user_choice
    end

    def close(number, intent, steps, reason)
      @prompter.warn(reason)
      Round.new(number:, intent:, steps:, closed_reason: reason)
    end

    def session_latencies
      @rounds.flat_map { |round| round.steps.map { |step| step.decision.latency_ms } }
    end

    def banner
      @prompter.say(@c.bold(@c.cyan("Yenilik Algoritması · Jev + TRIZ")))
      @prompter.say("Her seçimini Jev (System 1 karar modeli) de paralel olarak yapacak; " \
                    "modelin cevabı karnede açılır.")
    end

    def session_summary
      return if @rounds.size < 2

      steps = @rounds.flat_map(&:steps)
      results = steps.map(&:score)
      @prompter.say(@c.bold("\n══════ OTURUM ÖZETİ (#{@rounds.size} tur) ══════"))
      @rounds.each do |round|
        round_results = round.steps.map(&:score)
        @prompter.say("  Tur #{round.number}: #{round_results.sum(&:points)} puan · " \
                      "#{round_results.sum(&:penalty)} ceza · #{Scorer.badge(round_results)}")
      end
      @prompter.say("  Toplam: #{results.sum(&:points)} puan · #{results.sum(&:penalty)} ceza")
      @report_card.render_speed_note(session_latencies)
    end
  end
end
