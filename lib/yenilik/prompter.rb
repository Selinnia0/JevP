# frozen_string_literal: true

module Yenilik
  # Girdi akışı kapandığında (Ctrl-D / boş StringIO) fırlatılır.
  class InputClosed < StandardError; end

  # Terminal etkileşimi: numaralı menü, serbest metin ve evet/hayır soruları.
  class Prompter
    def initialize(input:, output:, palette:)
      @input = input
      @output = output
      @c = palette
    end

    def say(text = "")
      @output.puts(text)
    end

    def warn(text)
      say(@c.yellow("⚠ #{text}"))
    end

    def ask_text(label)
      loop do
        @output.print(@c.bold("#{label}: "))
        text = read_line.strip
        return text unless text.empty?

        warn("Boş girdi kabul edilmiyor, lütfen bir şey yaz.")
      end
    end

    # options: Symbol → Catalog::Entry. Seçilen Symbol anahtarı döndürür.
    def choose(title, options)
      entries = options.values
      say
      say(@c.bold(@c.cyan(title)))
      entries.each.with_index(1) do |entry, i|
        triz = entry.key == :none ? "" : @c.dim("  (TRIZ #{entry.triz})")
        say("  #{i}) #{entry.name}#{triz}")
      end
      loop do
        @output.print(@c.bold("Seçimin [1-#{entries.size}]: "))
        answer = read_line.strip
        index = Integer(answer, exception: false)
        return entries[index - 1].key if index&.between?(1, entries.size)

        warn("Geçersiz seçim: 1 ile #{entries.size} arasında bir sayı gir.")
      end
    end

    def yes?(label)
      loop do
        @output.print(@c.bold("#{label} (e/h): "))
        case read_line.strip.downcase
        when "e", "evet", "y", "yes" then return true
        when "h", "hayır", "hayir", "n", "no" then return false
        else warn("Lütfen 'e' ya da 'h' yaz.")
        end
      end
    end

    # Modelin cevabını açmadan yalnızca yanıt süresini gösterir.
    def latency_notice(latency_ms)
      say(@c.dim("  ⚡ Jev bu adımı #{latency_ms} ms'de yanıtladı (cevabı karnede açılacak)"))
    end

    private

    def read_line
      line = @input.gets
      raise InputClosed if line.nil?

      line
    end
  end
end
