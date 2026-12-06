# frozen_string_literal: true

require_relative "palette"
require_relative "scorer"

module Yenilik
  # Renkli tablo karne ve hız notu (ANSI, gem yok).
  class ReportCard
    # Kaynaklı referans rakamlar (README'de linkleriyle tekrarlanır).
    SPEED_SOURCE = "https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/"
    REFERENCES = [
      [:jev, "Jev, OpenRouter Banking77 testi (medyan)", 175, "The New Stack"],
      [:llm, "Claude Opus 5, aynı Banking77 testi", 2_300, "The New Stack"],
      [:llm, "Claude sesli yanıtı (30 Kasım 2026 dersi)", 10_000, "ders ölçümü, yaklaşık"]
    ].freeze

    STATUS_NOTES = {
      model_none: "Model, seçeneklerin hiçbirinin niyete uymadığını düşünüyor",
      low_confidence: "Model kararsız (confidence %.2f < %.2f)",
      unanswered: "Model yanıtlamadı: %s"
    }.freeze

    HEADERS = ["Adım", "Model 1.", "Model 2.", "Sen", "Puan", "Ceza", "Jev ms"].freeze
    RIGHT_ALIGNED = [4, 5, 6].freeze

    def initialize(output:, palette:)
      @out = output
      @c = palette
    end

    # round: Game::Round, session_latencies: oturumdaki tüm Jev ölçümleri (ms)
    def render(round, session_latencies:)
      @out.puts
      @out.puts(@c.bold(@c.cyan("══════ KARNE · Tur #{round.number} ══════")))
      @out.puts("Niyet: #{@c.bold(round.intent.inspect)}")
      @out.puts
      render_table(round.steps)
      @out.puts
      round.steps.each { |step| @out.puts(step_sentence(step)) }
      @out.puts(@c.yellow("⚠ #{round.closed_reason}")) if round.closed_reason
      @out.puts
      render_totals(round.steps)
      @out.puts
      render_speed_note(session_latencies)
    end

    def render_totals(steps)
      results = steps.map(&:score)
      points = results.sum(&:points)
      penalty = results.sum(&:penalty)
      scored = results.count(&:scored?)
      cost = steps.sum { |s| s.decision.cost.to_f }
      @out.puts("#{@c.bold('Toplam:')} #{points} puan · #{penalty} ceza " \
                "(#{scored}/#{steps.size} adım puanlandı) · Jev maliyeti $#{format('%.6f', cost)}")
      @out.puts("#{@c.bold('Rozet:')} #{@c.paint(Scorer.badge(results), :bold, :magenta)}")
    end

    def render_speed_note(latencies)
      @out.puts(@c.bold("Hız notu") + @c.dim(" (uçtan uca: ağ + model, bu makineden ölçüldü)"))
      if latencies.empty?
        @out.puts("  Bu oturumda ölçüm yok.")
        return
      end

      average = (latencies.sum.to_f / latencies.size).round
      @out.puts("  Bu oturumda Jev ortalaması : #{@c.green("#{average} ms")} " \
                "(n=#{latencies.size}, min #{latencies.min}, max #{latencies.max})")
      REFERENCES.each do |kind, label, ms, source|
        comparison = speed_comparison(kind, ms, average)
        @out.puts("  #{label.ljust(42)} #{ms.to_s.rjust(6)} ms → #{comparison} [#{source}]")
      end
      @out.puts(@c.dim("  Kaynak: #{SPEED_SOURCE}"))
    end

    private

    def speed_comparison(kind, reference_ms, average)
      if kind == :jev
        diff = average - reference_ms
        return "bu oturum #{diff.positive? ? '+' : ''}#{diff} ms fark (ağ gecikmesi dahil)"
      end

      ratio = reference_ms.to_f / [average, 1].max
      return "Jev bundan ~#{format('%.1f', ratio)} kat hızlı" if ratio >= 1

      "Jev bundan ~#{format('%.1f', 1 / ratio)} kat yavaş"
    end

    def render_table(steps)
      rows = steps.map { |step| row_for(step) }
      widths = HEADERS.each_index.map do |i|
        ([HEADERS[i]] + rows.map { |r| r[i].first }).map { |t| Palette.visible_length(t) }.max
      end

      @out.puts(border("┌", "┬", "┐", widths))
      @out.puts(line(HEADERS.map { |h| [h, [:bold]] }, widths))
      @out.puts(border("├", "┼", "┤", widths))
      rows.each { |row| @out.puts(line(row, widths)) }
      @out.puts(border("└", "┴", "┘", widths))
    end

    # Her hücre: [düz metin, stil listesi]. Hizalama düz metinle yapılır, renk sonra eklenir.
    def row_for(step)
      decision = step.decision
      score = step.score
      first, second = decision.ranked.first(2)
      user_label = step.options.fetch(step.user_choice).short
      [
        [step.title, []],
        [first ? option_label(step, first) : "—", []],
        [second ? option_label(step, second) : "—", [:dim]],
        [user_label, user_styles(score)],
        score.scored? ? [score.points.to_s, []] : ["—", [:magenta]],
        score.scored? ? [score.penalty.to_s, score.penalty.zero? ? [:green] : [:red]] : ["—", [:magenta]],
        [decision.latency_ms.to_s, []]
      ]
    end

    def option_label(step, (key, probability))
      "#{percent(probability)} #{step.options.fetch(key).short}"
    end

    def user_styles(score)
      return [:magenta] unless score.scored?

      case score.rank
      when 1 then [:green]
      when 2 then [:yellow]
      else [:red]
      end
    end

    def step_sentence(step)
      decision = step.decision
      score = step.score
      user_name = step.options.fetch(step.user_choice).name
      model_part =
        if decision.answered?
          first, second = decision.ranked.first(2)
          text = "Model #{percent(first.last)} #{step.options.fetch(first.first).name} dedi"
          second ? "#{text} (2. güçlü: #{percent(second.last)} #{step.options.fetch(second.first).name})." : "#{text}."
        else
          "Model yanıt vermedi."
        end

      result_part =
        if score.scored?
          "#{score.points} puan, #{score.penalty} ceza"
        else
          @c.paint("İNSANA DEVREDİLDİ — #{status_note(step)}", :bold, :magenta)
        end

      "#{@c.bold(step.title)}: #{model_part} Sen #{user_name} dedin → #{result_part} · Jev #{decision.latency_ms} ms"
    end

    def status_note(step)
      case step.score.status
      when :low_confidence
        format(STATUS_NOTES.fetch(:low_confidence), step.decision.confidence, Scorer::CONFIDENCE_THRESHOLD)
      when :unanswered
        format(STATUS_NOTES.fetch(:unanswered), step.decision.reason)
      else
        STATUS_NOTES.fetch(step.score.status)
      end
    end

    def percent(probability)
      "%#{(probability * 100).round}"
    end

    def border(left, middle, right, widths)
      left + widths.map { |w| "─" * (w + 2) }.join(middle) + right
    end

    def line(cells, widths)
      parts = cells.each_with_index.map do |(text, styles), i|
        pad = " " * (widths[i] - Palette.visible_length(text))
        painted = @c.paint(text, *styles)
        RIGHT_ALIGNED.include?(i) ? "#{pad}#{painted}" : "#{painted}#{pad}"
      end
      "│ #{parts.join(' │ ')} │"
    end
  end
end
