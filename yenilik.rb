# frozen_string_literal: true

# Kullanım:
#   export OPENROUTER_API_KEY=...
#   ruby yenilik.rb

require_relative "lib/yenilik/game"

begin
  api_key = ENV.fetch("OPENROUTER_API_KEY")
rescue KeyError
  warn "Hata: OPENROUTER_API_KEY ortam değişkeni tanımlı değil."
  warn "Önce `export OPENROUTER_API_KEY=...` ile anahtarını tanımla, sonra `ruby yenilik.rb` çalıştır."
  warn "Model olmadan oyun başlatılmaz; rastgele ya da sabit bir cevaba düşülmez."
  exit 1
end

if api_key.strip.empty?
  warn "Hata: OPENROUTER_API_KEY boş. Geçerli bir OpenRouter API anahtarı tanımla."
  exit 1
end

begin
  client = Yenilik::DecisionClient.new(api_key:)
  color = $stdout.tty? && !ENV.key?("NO_COLOR")
  exit Yenilik::Game.new(client:, input: $stdin, output: $stdout, color:).run
rescue Interrupt
  puts "\nÇıkılıyor."
  exit 130
end
