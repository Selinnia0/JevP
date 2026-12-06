# Yenilik Algoritması (Jev + TRIZ)

Bir yazılım mühendisliği problemini dört adımda ele alan bir Ruby CLI: **Niyet → Problem → Çelişki → TRIZ Çözüm → Karne**.
Siz her adımda bir seçim yaparken aynı seçenekler arka planda [Jev](https://openrouter.ai/models/typesafe/jev-1.13-20260917)'e de gönderilir. Jev, TypeSafe AI'ın metin üretmeyen, önceden tanımlı seçeneklere olasılık veren "System 1" karar modelidir. Modelin cevabı karnede açılır. Karnede seçiminiz modelin olasılıklarıyla puanlanır ve Jev'in yanıt süresi (ms) LLM hızlarıyla karşılaştırılır.

## Kurulum ve çalıştırma

Gereksinimler: Ruby **3.4.x** (`.ruby-version`). Gem gerekmez, yalnızca standart kütüphane kullanılır. Bir [OpenRouter](https://openrouter.ai) API anahtarı ve hesapta az da olsa kredi gerekir: Jev'in girdi fiyatı 1M token başına $0,042, çıktı fiyatı $0'dır ([model sayfası](https://openrouter.ai/models/typesafe/jev-1.13-20260917)).

```sh
git clone <bu-repo>
cd <bu-repo>
export OPENROUTER_API_KEY=...   # anahtarı koda ya da commit'e asla yazmayın
ruby yenilik.rb
```

Anahtarı her seferinde yazmak istemezseniz repo köküne bir `.env` dosyası koyabilirsiniz. Bu dosya `.gitignore` içinde olduğu için git'e girmez:

```sh
echo 'OPENROUTER_API_KEY=...' > .env
set -a; . ./.env; set +a   # .env'deki değişkeni bu terminal oturumuna yükler
ruby yenilik.rb
```

Program anahtarı yalnızca ortam değişkeninden okur. `.env` dosyasını kendisi açmaz, bu yüzden yukarıdaki yükleme satırı gerekir.

Testler ağsız çalışır:

```sh
rake test
# ya da
ruby -Ilib -Itest -e 'Dir["test/**/*_test.rb"].each { |f| require_relative f }'
```

Renkleri kapatmak için `NO_COLOR=1 ruby yenilik.rb` kullanılabilir.

## Akış

1. **Niyet:** Serbest metin girilir (ör. "Uygulamam çok yavaş"). Boş girdi kabul edilmez.
2. **Problem:** 5 problem ve "hiçbiri" seçeneği gösterilir. Jev'e `state` olarak niyet gider.
3. **Çelişki (3a)** ve **Çözüm (3b):** Seçilen problemin 4 çelişkisi gösterilir. Ardından matris hücresinin 4 çözüm adayı gösterilir. Her listeye "hiçbiri" eklenir. Her adım **ayrı** bir Decisions isteğidir, çünkü aynı istekteki sorular birbirinin cevabını göremez ([Jev tutorial](https://openrouter.ai/docs/guides/community/jev-tutorial)).
4. **Karne:** Her adım için modelin 1. ve 2. seçeneği yüzdeleriyle, sizin seçiminiz, puan, ceza ve Jev'in ms cinsinden süresi gösterilir. Altta toplam puan, rozet ve hız notu yer alır. Ardından "Yeni tur? (e/h)" diye sorulur. Birden fazla tur oynanırsa sonda bir oturum özeti basılır.

Jev çağrısı, soru ekrana gelmeden önce bir `Thread` içinde başlatılır. Böylece model siz düşünürken eşzamanlı çalışır. Süre yalnızca HTTP isteğinin etrafında `CLOCK_MONOTONIC` ile ölçülür ve **uçtan uca** bir değerdir (ağ gecikmesi + model).

### Puanlama

| Durum | Adım puanı | Ceza |
| --- | --- | --- |
| Seçiminiz = modelin 1. seçimi | `round(100 × p_sizin)` | 0 |
| Seçiminiz = modelin 2. seçimi | `round(100 × p_sizin)` | 2 |
| Seçiminiz = 3. veya daha aşağı | `round(100 × p_sizin)` | 5 |
| Fail-closed tetiklendi | puanlanmaz | 0 ("İNSANA DEVREDİLDİ") |

Rozet toplam cezaya göre verilir: 0 → *Altshuller'in Çırağı*, 1–4 → *Kalfa*, 5 ve üzeri → *Tekrar Dene*.

### Fail-closed davranış

Jev'de yerleşik bir "hiçbiri" yanıtı yoktur. Rehber, `refusal`, eksik anahtar ya da beklenmeyen tip geldiğinde cevabı "yanıtlanmadı" saymayı öneriyor ([Decisions rehberi](https://openrouter.ai/docs/guides/features/decisions)). Bu yüzden:

- Her seçenek listesine `none` seçeneğini **biz** ekliyoruz. Model `none` seçerse "Model, seçeneklerin hiçbirinin niyete uymadığını düşünüyor" uyarısı basılır ve adım puanlanmaz.
- `confidence < 0,5` ise "Model kararsız" uyarısı basılır. 0,5 bizim seçtiğimiz başlangıç eşiğidir, TypeSafe'in önerisi değildir. Blog, eşiğin etiketli örneklerle ayarlanmasını öneriyor ([What is Jev?](https://openrouter.ai/blog/insights/what-is-jev/)).
- `refusal`, eksik anahtar, beklenmeyen tip ya da katalog dışı bir seçenek gelirse adım "yanıtlanmadı" sayılır.
- Kullanıcı problem adımında "hiçbiri" seçerse tur kapanır ("Problem kümesinde yok, yeni niyet gir").
- Anahtar eksikse, bir ağ hatası olursa ya da API 4xx/5xx dönerse program anlaşılır bir mesajla durur. **Hiçbir koşulda rastgele ya da sabit bir cevaba düşmez.**

## Örnek karne çıktısı (gerçek çalıştırma)

Aşağıdaki çıktı, 7 Aralık 2026'da gerçek bir OpenRouter anahtarıyla `ruby yenilik.rb` çalıştırılarak alındı (model: `typesafe/jev-1.13`, `NO_COLOR=1`). Olasılıklar ve ms değerleri Jev'in gerçek yanıtlarıdır. Okunabilirlik için seçim menüleri çıkarıldı, karneler ve oturum özeti olduğu gibi bırakıldı.

Oturumda yapılan seçimler:

| Tur | Niyet | Problem | Çelişki | Çözüm |
| --- | --- | --- | --- | --- |
| 1 | "Uygulamam çok yavaş, her istekte veritabanına gidiyoruz" | Performans | Maliyet | Önbellekleme |
| 2 | "AI ile günde 10.000 satır kod üretiyoruz, code review darboğaz oldu" | Review kapasitesi | İnceleme süresi | AI ön-inceleme |
| 3 | "Ofisteki kahve makinesi sürekli bozuluyor" | Hiçbiri (tur kapanır) | — | — |

Öne çıkanlar: 2. turun çelişki adımında modelin confidence değeri 0,44 olarak eşiğin altında kaldı, bu yüzden adım puanlanmadı ve "İNSANA DEVREDİLDİ" olarak işaretlendi (fail-closed). 3. turda kullanıcı "hiçbiri" seçti ve tur kapandı. Model de bu niyete %35 "hiçbiri" olasılığı verdi.

```text
══════ KARNE · Tur 1 ══════
Niyet: "Uygulamam çok yavaş, her istekte veritabanına gidiyoruz"

┌───────────────────┬──────────────────┬────────────┬──────────────┬──────┬──────┬────────┐
│ Adım              │ Model 1.         │ Model 2.   │ Sen          │ Puan │ Ceza │ Jev ms │
├───────────────────┼──────────────────┼────────────┼──────────────┼──────┼──────┼────────┤
│ Adım 2 · Problem  │ %100 Performans  │ %0 Bakım   │ Performans   │  100 │    0 │    702 │
│ Adım 3a · Çelişki │ %87 Tutarlılık   │ %5 Hiçbiri │ Maliyet      │    4 │    5 │    398 │
│ Adım 3b · Çözüm   │ %90 Önbellekleme │ %5 TTL/LRU │ Önbellekleme │   90 │    0 │    426 │
└───────────────────┴──────────────────┴────────────┴──────────────┴──────┴──────┴────────┘

Adım 2 · Problem: Model %100 Yanıt süresi / performans dedi (2. güçlü: %0 Kod tekrarı / bakım zorluğu). Sen Yanıt süresi / performans dedin → 100 puan, 0 ceza · Jev 702 ms
Adım 3a · Çelişki: Model %87 Veri bayatlar, tutarlılık bozulur dedi (2. güçlü: %5 Hiçbiri bozulmuyor / listede yok). Sen Bellek / altyapı maliyeti artar dedin → 4 puan, 5 ceza · Jev 398 ms
Adım 3b · Çözüm: Model %90 Önbellekleme dedi (2. güçlü: %5 TTL / LRU ile geçersiz kılma). Sen Önbellekleme dedin → 90 puan, 0 ceza · Jev 426 ms

Toplam: 194 puan · 5 ceza (3/3 adım puanlandı) · Jev maliyeti $0.000061
Rozet: Tekrar Dene

Hız notu (uçtan uca: ağ + model, bu makineden ölçüldü)
  Bu oturumda Jev ortalaması : 509 ms (n=3, min 398, max 702)
  Jev, OpenRouter Banking77 testi (medyan)      175 ms → bu oturum +334 ms fark (ağ gecikmesi dahil) [The New Stack]
  Claude Opus 5, aynı Banking77 testi          2300 ms → Jev bundan ~4.5 kat hızlı [The New Stack]
  Claude sesli yanıtı (30 Kasım 2026 dersi)   10000 ms → Jev bundan ~19.6 kat hızlı [ders ölçümü, yaklaşık]
  Kaynak: https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/


══════ KARNE · Tur 2 ══════
Niyet: "AI ile günde 10.000 satır kod üretiyoruz, code review darboğaz oldu"

┌───────────────────┬────────────────────────┬─────────────────────┬───────────────────┬──────┬──────┬────────┐
│ Adım              │ Model 1.               │ Model 2.            │ Sen               │ Puan │ Ceza │ Jev ms │
├───────────────────┼────────────────────────┼─────────────────────┼───────────────────┼──────┼──────┼────────┤
│ Adım 2 · Problem  │ %100 Review kapasitesi │ %0 Bakım            │ Review kapasitesi │  100 │    0 │    411 │
│ Adım 3a · Çelişki │ %55 Hata riski         │ %27 İnceleme süresi │ İnceleme süresi   │    — │    — │    390 │
│ Adım 3b · Çözüm   │ %90 AI ön-inceleme     │ %4 Asenkron kuyruk  │ AI ön-inceleme    │   90 │    0 │    404 │
└───────────────────┴────────────────────────┴─────────────────────┴───────────────────┴──────┴──────┴────────┘

Adım 2 · Problem: Model %100 Kod üretimi ve inceleme kapasitesi dedi (2. güçlü: %0 Kod tekrarı / bakım zorluğu). Sen Kod üretimi ve inceleme kapasitesi dedin → 100 puan, 0 ceza · Jev 411 ms
Adım 3a · Çelişki: Model %55 Hata riski artar dedi (2. güçlü: %27 İnceleme ve bekleme süresi uzar). Sen İnceleme ve bekleme süresi uzar dedin → İNSANA DEVREDİLDİ — Model kararsız (confidence 0.44 < 0.50) · Jev 390 ms
Adım 3b · Çözüm: Model %90 AI ön-inceleme, insan yalnız yüksek riske bakar dedi (2. güçlü: %4 Asenkron kuyruk / toplu işleme). Sen AI ön-inceleme, insan yalnız yüksek riske bakar dedin → 90 puan, 0 ceza · Jev 404 ms

Toplam: 190 puan · 0 ceza (2/3 adım puanlandı) · Jev maliyeti $0.000063
Rozet: Altshuller'in Çırağı

Hız notu (uçtan uca: ağ + model, bu makineden ölçüldü)
  Bu oturumda Jev ortalaması : 455 ms (n=6, min 390, max 702)
  Jev, OpenRouter Banking77 testi (medyan)      175 ms → bu oturum +280 ms fark (ağ gecikmesi dahil) [The New Stack]
  Claude Opus 5, aynı Banking77 testi          2300 ms → Jev bundan ~5.1 kat hızlı [The New Stack]
  Claude sesli yanıtı (30 Kasım 2026 dersi)   10000 ms → Jev bundan ~22.0 kat hızlı [ders ölçümü, yaklaşık]
  Kaynak: https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/


══════ KARNE · Tur 3 ══════
Niyet: "Ofisteki kahve makinesi sürekli bozuluyor"

┌──────────────────┬──────────────────┬─────────────┬─────────┬──────┬──────┬────────┐
│ Adım             │ Model 1.         │ Model 2.    │ Sen     │ Puan │ Ceza │ Jev ms │
├──────────────────┼──────────────────┼─────────────┼─────────┼──────┼──────┼────────┤
│ Adım 2 · Problem │ %65 Güvenilirlik │ %35 Hiçbiri │ Hiçbiri │   35 │    2 │    476 │
└──────────────────┴──────────────────┴─────────────┴─────────┴──────┴──────┴────────┘

Adım 2 · Problem: Model %65 Hata ve kesinti sıklığı dedi (2. güçlü: %35 Hiçbiri niyetime uymuyor). Sen Hiçbiri niyetime uymuyor dedin → 35 puan, 2 ceza · Jev 476 ms
⚠ Problem kümesinde yok, yeni niyet gir. Tur kapandı.

Toplam: 35 puan · 2 ceza (1/1 adım puanlandı) · Jev maliyeti $0.000020
Rozet: Kalfa

Hız notu (uçtan uca: ağ + model, bu makineden ölçüldü)
  Bu oturumda Jev ortalaması : 458 ms (n=7, min 390, max 702)
  Jev, OpenRouter Banking77 testi (medyan)      175 ms → bu oturum +283 ms fark (ağ gecikmesi dahil) [The New Stack]
  Claude Opus 5, aynı Banking77 testi          2300 ms → Jev bundan ~5.0 kat hızlı [The New Stack]
  Claude sesli yanıtı (30 Kasım 2026 dersi)   10000 ms → Jev bundan ~21.8 kat hızlı [ders ölçümü, yaklaşık]
  Kaynak: https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/


══════ OTURUM ÖZETİ (3 tur) ══════
  Tur 1: 194 puan · 5 ceza · Tekrar Dene
  Tur 2: 190 puan · 0 ceza · Altshuller'in Çırağı
  Tur 3: 35 puan · 2 ceza · Kalfa
  Toplam: 419 puan · 7 ceza
Hız notu (uçtan uca: ağ + model, bu makineden ölçüldü)
  Bu oturumda Jev ortalaması : 458 ms (n=7, min 390, max 702)
  Jev, OpenRouter Banking77 testi (medyan)      175 ms → bu oturum +283 ms fark (ağ gecikmesi dahil) [The New Stack]
  Claude Opus 5, aynı Banking77 testi          2300 ms → Jev bundan ~5.0 kat hızlı [The New Stack]
  Claude sesli yanıtı (30 Kasım 2026 dersi)   10000 ms → Jev bundan ~21.8 kat hızlı [ders ölçümü, yaklaşık]
  Kaynak: https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/
```

## Hız: Jev ile generative LLM karşılaştırması

| Ölçüm | Değer | Kaynak |
| --- | --- | --- |
| Jev, OpenRouter sağlayıcı P50 | 0,08 s | [OpenRouter model sayfası](https://openrouter.ai/models/typesafe/jev-1.13-20260917) |
| Jev, TypeSafe beyanı | 70–500 ms | [The New Stack](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/) |
| Banking77: Jev | medyan 175 ms, %81 doğruluk | [The New Stack](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/) |
| Banking77: Claude Opus 5 | 2,3 s, %84,4 doğruluk, yaklaşık 22 kat maliyet | [The New Stack](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/) |
| Claude sesli yanıtı | yaklaşık 10 s | 30 Kasım 2026 YZM dersi, ders içi ölçüm |
| **Bu projede ölçülen Jev (uçtan uca)** | ortalama 458 ms (n=7, min 390, max 702) | Yukarıdaki gerçek çalıştırma, 7 Aralık 2026 |

Karnedeki "bu oturumda" değeri bu makineden yapılan canlı ölçümdür ve ağ gecikmesini de içerir. Bu yüzden sağlayıcı P50 değerinden yüksek çıkması beklenir.

## Fortune 500 + Jev: Workday örneği

### Kanıtlanmış kullanım: Workday

Kaynakla doğrulanabilen tek isimli Fortune 500 örneği **Workday**.

| Kanıt halkası | Ne gösteriyor | Kaynak |
| --- | --- | --- |
| Workday bir Fortune 500 şirketi | Workday listeye 2024'te 490. sıradan girdi. Fortune'un şirket profili sıralamayı 2026 dahil gösteriyor (mali yıl Ocak 2026 geliri: $9.552M) | [Fortune, 2024](https://fortune.com/2024/06/05/fortune-500-workday-hr-software-company-debut/), [Fortune profil](https://fortune.com/company/workday/fortune500/) |
| Workday, Jev'i üründe kullanıyor | AI asistanı Sana, her ekranı kullanıcı yazarken oluşturuyor. Arayüzü bir LLM çizmiyor. Jev, Workday'in önceden tasarladığı bileşenler arasından seçim yapıyor (maaş sorusunda tutar kartı, izin talebinde tarih seçici gibi) | [The New Stack, 13 Ekim 2026, Frederic Lardinois](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/) |
| Neden LLM değil de Jev | Workday Chief AI Officer'ı Joel Hellermark'a göre tamamen modelin ürettiği arayüzler "oldukça yavaş". Tasarım bileşenleri verilmiş bir sınıflandırma modeli ise neredeyse anında yanıt verebiliyor | [The New Stack](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/) |
| Sözleşmesel iz | The New Stack'e göre Workday, TypeSafe'i alt işlemci (subprocessor) listesine ekledi. Kayıt tüm ürün hatlarını kapsıyor; amaç doğal dil işleme, niyet sınıflandırma ve güven puanlaması | [The New Stack](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/), [Workday subprocessor PDF](https://www.workday.com/content/dam/web/en-us/documents/legal/workday-subprocessors.pdf) |

**Problem:** Sana her soruya uygun ekranı göstermeli. Ekranı bir LLM'e ürettirmek, kullanıcı yazarken yetişemeyecek kadar yavaş.
**Çözüm:** Ekran parçaları Workday'in önceden tasarladığı kapalı bir küme. Jev, kullanıcının niyetine göre bu kümeden seçim yapıyor. Bu, projenin kendisiyle aynı fikir: metin üretmek yerine sabit bir seçenek kümesinden refleks hızında seçim.
**Neden LLM değil:** Hız. OpenRouter'ın Banking77 testinde Jev'in medyanı 175 ms, Claude Opus 5'in süresi 2,3 s.

### İddia ile kanıtı ayırmak

| İddia | Sahibi | Durum | Kaynak |
| --- | --- | --- | --- |
| Fortune 500'ün üçte biri Jev kullanıyor | TypeSafe | Şirket beyanı. Bloomberg'e göre şirket hiçbir ismi açıklamayı kabul etmedi | [TypeSafe blog](https://typesafe.ai/blog/series-ai), [Bloomberg, 9 Ekim 2026](https://www.bloomberg.com/news/articles/2026-10-09/andreessen-horowitz-backs-jev-maker-at-7-5-billion-value) |
| Fortune 500'ün %25'i Jev'i entegre etti | a16z (yatırımcı) | Yatırımcı beyanı; TypeSafe'in rakamıyla çelişiyor | [Implicator](https://www.implicator.ai/typesafe-ai-raises-870-million-for-jev-as-openai-amazon-and-cloudflare-ship-rivals/) |
| Üretimde müşterilere milyonlarca dolar tasarruf | TypeSafe | Rakam ve müşteri adı verilmedi | [TypeSafe blog](https://typesafe.ai/blog/series-ai) |
| TypeSafe'in yayımladığı tek vaka çalışması Jack & Jill | The New Stack | Doğrulanmış, ancak Jack & Jill bir Fortune 500 şirketi değil | [The New Stack](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/) |

Derste geçen "Bloomberg'e göre ~167 şirket" rakamı, "üçte bir" ifadesinin 500'e uygulanmış halidir ve şirketin kendi beyanıdır ([Implicator](https://www.implicator.ai/typesafe-ai-raises-870-million-for-jev-as-openai-amazon-and-cloudflare-ship-rivals/)). Bu yüzden tek başına "bir Fortune 500 şirketinde gerçek kullanım" kanıtı sayılmaz.

## TRIZ ve yazılım çelişki matrisi

TRIZ'de bir parametreyi iyileştirmek başka bir parametreyi bozar. Bu durum "teknik çelişki" olarak adlandırılır. Çelişki matrisi, iyileştirilen ve bozulan parametre çiftine göre denenecek buluş ilkelerini önerir. Genrich Altshuller TRIZ'i 1946'da geliştirmeye başladı. Samsung'da TRIZ terfi için zorunlu bir yetkinliktir ([Wikipedia: TRIZ](https://en.wikipedia.org/wiki/TRIZ)). Parametre ve ilke numaraları ODTÜ OCW listelerinden alındı ([39 parametre](https://ocw.metu.edu.tr/file.php/62/home/lecture/triz/39_engineering_parameters.htm), [40 ilke](https://ocw.metu.edu.tr/file.php/62/home/lecture/triz/40_inventive_principles.htm)).

> **Not:** Yazılım kavramlarının TRIZ parametre ve ilkelerine eşlenmesi **bu proje için yapılmış bir analojidir**, TRIZ literatüründen alınmamıştır. Matristeki hücreler ders tartışması için tasarlandı; Altshuller'in orijinal 39×39 matrisinden okunmadı.

Matris [lib/yenilik/catalog.rb](lib/yenilik/catalog.rb) dosyasındadır: 5 problem × 4 çelişki, her hücrede 4 çözüm adayı. Çözüm adaylarını matris deterministik olarak üretir. Jev yalnızca bu adaylar arasından seçim yapar, aday üretmez. Derste verilen "Önbellekleme / Paralelleştirme" örneğinin matrise oturması için `performance × resource_cost` hücresinde `async_queue` yerine `parallelization` kullanıldı.

## Proje yapısı

```text
yenilik.rb                       giriş noktası
lib/yenilik/catalog.rb           tablolar + MATRIX
lib/yenilik/decision_client.rb   OpenRouter Decisions API istemcisi (tek URL/model yeri, ms ölçümü)
lib/yenilik/decision.rb          yanıt değer nesnesi
lib/yenilik/step_runner.rb       paralel adım: model thread'i + kullanıcı girdisi
lib/yenilik/scorer.rb            olasılık tabanlı puan/ceza, rozet
lib/yenilik/report_card.rb       renkli tablo karne + hız notu
lib/yenilik/game.rb              tur döngüsü, çoklu tur
test/                            Minitest (ağsız)
```

## Kaynakça

**Jev ve Decisions API**
- [OpenRouter: Jev 1.13 model sayfası](https://openrouter.ai/models/typesafe/jev-1.13-20260917)
- [OpenRouter: Jev hub](https://openrouter.ai/docs/guides/community/jev)
- [OpenRouter: Jev tutorial](https://openrouter.ai/docs/guides/community/jev-tutorial)
- [OpenRouter: Decisions API rehberi](https://openrouter.ai/docs/guides/features/decisions)
- [OpenRouter: Decisions API referansı](https://openrouter.ai/docs/api/api-reference/alphadecisions/submit-a-decisions-request)
- [OpenRouter blog: What Is Jev?](https://openrouter.ai/blog/insights/what-is-jev/)

**Fortune 500 + Jev**
- [The New Stack: Workday is using TypeSafe's Jev to build user interfaces on the fly (13 Eki 2026)](https://thenewstack.io/workday-is-using-typesafes-jev-to-build-user-interfaces-on-the-fly/)
- [Workday subprocessor listesi (PDF)](https://www.workday.com/content/dam/web/en-us/documents/legal/workday-subprocessors.pdf)
- [Fortune: Workday Fortune 500'e girdi (2024)](https://fortune.com/2024/06/05/fortune-500-workday-hr-software-company-debut/)
- [Fortune: Workday şirket profili](https://fortune.com/company/workday/fortune500/)
- [TypeSafe blog: Series A duyurusu](https://typesafe.ai/blog/series-ai)
- [Bloomberg: Andreessen Horowitz Backs Jev Maker at $7.5 Billion Value (9 Eki 2026)](https://www.bloomberg.com/news/articles/2026-10-09/andreessen-horowitz-backs-jev-maker-at-7-5-billion-value)
- [Implicator: TypeSafe AI raises $870 million (11 Eki 2026)](https://www.implicator.ai/typesafe-ai-raises-870-million-for-jev-as-openai-amazon-and-cloudflare-ship-rivals/)

**TRIZ**
- [Wikipedia: TRIZ](https://en.wikipedia.org/wiki/TRIZ)
- [ODTÜ OCW: 39 mühendislik parametresi](https://ocw.metu.edu.tr/file.php/62/home/lecture/triz/39_engineering_parameters.htm)
- [ODTÜ OCW: 40 buluş ilkesi](https://ocw.metu.edu.tr/file.php/62/home/lecture/triz/40_inventive_principles.htm)
