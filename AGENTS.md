# AGENTS.md — Yenilik Algoritması (Jev + TRIZ)

## Amaç
Bir yazılım mühendisliği problemini dört adımda (Niyet → Problem → Çelişki → TRIZ Çözüm) ele alan bir Ruby CLI.
Kullanıcının her seçimi, OpenRouter Decisions API üzerinden Jev'in (System 1 karar modeli) kalibreli olasılıklarıyla karşılaştırılır ve sonunda renkli bir karne basılır.

## Çalıştırma
```sh
export OPENROUTER_API_KEY=...   # anahtar yalnızca ortam değişkeninden okunur
ruby yenilik.rb
```

## Test (ağsız)
```sh
rake test
# ya da
ruby -Ilib -Itest -e 'Dir["test/**/*_test.rb"].each { |f| require_relative f }'
```

## Kesin yasaklar
- API anahtarı hiçbir dosyaya, teste, örneğe ya da commit mesajına yazılmaz. Yalnızca `ENV.fetch("OPENROUTER_API_KEY")`. `.env` git'te izlenmez. Teslimden önce `git log -p | grep -i "sk-or"` boş dönmeli.
- `rand`, `sample`, `shuffle` ya da sabit cevap, model kararının yerine hiçbir kod yolunda kullanılmaz. Sahte istemci (`FakeDecisionClient`, `FakeHttp`) yalnızca `test/` altındadır.
- Monkey patch, refinement ile çekirdek sınıf değişikliği ve `method_missing` yasak. Testlerde `Minitest::Mock#stub` ile sınıf metodu ezilmez; bağımlılıklar constructor'dan enjekte edilir (`Game.new(client:, input:, output:)`, `DecisionClient.new(api_key:, http:)`).
- Dokümanda bulunmayan API alanı, sürüm, fiyat, gecikme rakamı ya da müşteri adı uydurulmaz. Emin değilsen dur ve sor.
- Gem eklenmez. Yalnızca standart kütüphane: `net/http`, `uri`, `json`, `minitest` (+ test görevi için `rake`).

## Ruby alışkanlıkları
- Her dosyanın başında `# frozen_string_literal: true`; katalog sabitleri `.freeze`.
- JSON String anahtarlarla okunur; String → Symbol dönüşümü yalnızca `Decision.from_api` içinde yapılır. Katalog dışı anahtar → adım "yanıtlanmadı".
- Zorunlu alanlar `fetch`, isteğe bağlılar `dig` / `&.` ile okunur.
- Olasılık haritasının sırasına güvenilmez; sıralama `Decision#ranked` (`sort_by { -p }`) ile yapılır.
- Problem, çelişki ve çözüm adımları ayrı Decisions istekleridir (aynı istekteki sorular birbirini görmez).

## Fail-closed
- Model `none` seçerse, `confidence < 0.5` ise (`Scorer::CONFIDENCE_THRESHOLD`) ya da yanıt `refusal`/eksik/beklenmeyen ise adım puanlanmaz ("İNSANA DEVREDİLDİ").
- Kullanıcı Adım 2'de (ya da 3a'da) `none` seçerse tur kapanır.
- Eksik anahtar, ağ hatası, 4xx/5xx → anlaşılır mesajla çıkış (kod 1). Asla rastgele/sabit cevaba düşülmez.

## Dosya haritası
```text
yenilik.rb                       giriş noktası: anahtarı okur, Game.new(...).run
lib/yenilik/catalog.rb           problem / çelişki / çözüm tabloları + MATRIX (frozen, Symbol anahtar)
lib/yenilik/decision_client.rb   Net::HTTP + JSON; URL/model tek yerde; ms ölçümü; HTTP hata mesajları
lib/yenilik/decision.rb          yanıt değer nesnesi: choice, probabilities, confidence, latency_ms, status
lib/yenilik/step_runner.rb       bir adım: modeli thread'de başlat, kullanıcıya sor, eşleştir
lib/yenilik/scorer.rb            saf fonksiyon: (decision, kullanıcı seçimi) → puan, ceza, durum; rozet
lib/yenilik/prompter.rb          terminal girdisi: menü, serbest metin, e/h
lib/yenilik/palette.rb           ANSI renkleri (gem yok)
lib/yenilik/report_card.rb       renkli tablo karne + hız notu
lib/yenilik/game.rb              tur döngüsü, çoklu tur, oturum özeti
test/                            Minitest; support/ altında sahte HTTP ve sahte karar istemcisi
```
