# frozen_string_literal: true

module Yenilik
  # Problem, çelişki ve çözüm tabloları ile yazılıma uyarlanmış küçük çelişki matrisi.
  #
  # NOT: Yazılım kavramlarının TRIZ parametre/ilkelerine eşlenmesi bu proje için
  # yapılmış bir analojidir; matris hücreleri Altshuller'in orijinal matrisinden
  # okunmamıştır. Numaralar ODTÜ OCW listelerindeki numaralardır.
  module Catalog
    Entry = Data.define(:key, :name, :short, :triz)

    def self.entries(rows)
      rows.to_h { |key, name, short, triz| [key, Entry.new(key:, name:, short:, triz:)] }.freeze
    end
    private_class_method :entries

    # Adım 2: iyileştirilen parametre
    PROBLEMS = entries([
      [:performance,       "Yanıt süresi / performans",          "Performans",        "#9 Hız"],
      [:review_throughput, "Kod üretimi ve inceleme kapasitesi", "Review kapasitesi", "#39 Verimlilik"],
      [:reliability,       "Hata ve kesinti sıklığı",            "Güvenilirlik",      "#27 Güvenilirlik"],
      [:maintainability,   "Kod tekrarı / bakım zorluğu",        "Bakım",             "#34 Onarılabilirlik"],
      [:scalability,       "Yük artışına uyum",                  "Ölçeklenebilirlik", "#35 Uyarlanabilirlik"]
    ])

    # Adım 3a: bozulan parametre
    CONTRADICTIONS = entries([
      [:resource_cost,    "Bellek / altyapı maliyeti artar",                "Maliyet",         "#26 Madde miktarı"],
      [:consistency,      "Veri bayatlar, tutarlılık bozulur",              "Tutarlılık",      "#24 Bilgi kaybı"],
      [:complexity,       "Sistem karmaşıklığı artar",                      "Karmaşıklık",     "#36 Cihaz karmaşıklığı"],
      [:dependency,       "Dış bağımlılık doğar",                           "Bağımlılık",      "#30 Nesneye etki eden zararlı faktörler"],
      [:mastery,          "Ekibin kod üzerindeki teknik hâkimiyeti azalır", "Hâkimiyet",       "#37 Kontrol karmaşıklığı"],
      [:reliability_drop, "Hata riski artar",                               "Hata riski",      "#27 Güvenilirlik"],
      [:review_time,      "İnceleme ve bekleme süresi uzar",                "İnceleme süresi", "#25 Zaman kaybı"],
      [:time_to_ship,     "Teslim süresi uzar",                             "Teslim süresi",   "#25 Zaman kaybı"],
      [:performance_drop, "Sistem yavaşlar",                                "Yavaşlama",       "#9 Hız"]
    ])

    # Adım 3b: çözüm kataloğu
    SOLUTIONS = entries([
      [:caching,            "Önbellekleme",                                     "Önbellekleme",      "#10 Önceden eylem"],
      [:ttl_invalidation,   "TTL / LRU ile geçersiz kılma",                     "TTL/LRU",           "#34 Atma ve yenileme"],
      [:parallelization,    "Paralelleştirme",                                  "Paralelleştirme",   "#1 Bölümleme"],
      [:horizontal_scaling, "Yatay ölçekleme (stateless kopyalar)",             "Yatay ölçekleme",   "#5 Birleştirme"],
      [:async_queue,        "Asenkron kuyruk / toplu işleme",                   "Asenkron kuyruk",   "#19 Periyodik eylem"],
      [:hot_path_only,      "Yalnız sıcak yolu optimize et",                    "Sıcak yol",         "#3 Yerel kalite"],
      [:adapter_layer,      "Adapter / soyutlama katmanı",                      "Adapter katmanı",   "#24 Aracı"],
      [:extract_minimum,    "Yalnız gereken parçayı al",                        "Minimum parça",     "#2 Ayırma"],
      [:contract_tests,     "Sözleşme testi / shadow trafik",                   "Sözleşme testi",    "#26 Kopyalama"],
      [:observability,      "Ölçüm ve geri bildirim döngüsü",                   "Gözlemlenebilirlik", "#23 Geri bildirim"],
      [:staged_validation,  "Kademeli doğrulama (lint → test → insan)",         "Kademeli doğrulama", "#9 Önceden karşı eylem"],
      [:retry_redundancy,   "Retry + yedeklilik",                               "Retry/yedeklilik",  "#11 Önceden yastıklama"],
      [:ai_prereview,       "AI ön-inceleme, insan yalnız yüksek riske bakar", "AI ön-inceleme",    "#25 Kendi kendine hizmet"],
      [:small_batches,      "Küçük PR / dilimleme",                             "Küçük PR",          "#1 Bölümleme"],
      [:feature_flags,      "Feature flag / kademeli yayın",                    "Feature flag",      "#15 Dinamiklik"]
    ])

    # Her listeye bizim tarafımızdan eklenen "hiçbiri" seçeneği (Jev'de yerleşik değil).
    NONE = {
      problem: Entry.new(key: :none, name: "Hiçbiri niyetime uymuyor", short: "Hiçbiri", triz: "—"),
      contradiction: Entry.new(key: :none, name: "Hiçbiri bozulmuyor / listede yok", short: "Hiçbiri", triz: "—"),
      solution: Entry.new(key: :none, name: "Hiçbiri bu çelişkiyi çözmüyor", short: "Hiçbiri", triz: "—")
    }.freeze

    # problem → çelişki → 4 çözüm adayı.
    # performance × resource_cost hücresinde, dokümandaki öneriye uyularak
    # async_queue yerine parallelization kullanıldı (derste verilen
    # "Önbellekleme / Paralelleştirme" örneği matrise otursun diye).
    MATRIX = {
      performance: {
        resource_cost: %i[caching ttl_invalidation hot_path_only parallelization],
        consistency: %i[ttl_invalidation observability hot_path_only async_queue],
        complexity: %i[hot_path_only adapter_layer observability caching],
        dependency: %i[extract_minimum adapter_layer contract_tests caching]
      }.freeze,
      review_throughput: {
        mastery: %i[small_batches ai_prereview staged_validation observability],
        reliability_drop: %i[staged_validation ai_prereview feature_flags contract_tests],
        review_time: %i[ai_prereview small_batches staged_validation async_queue],
        complexity: %i[small_batches adapter_layer staged_validation observability]
      }.freeze,
      reliability: {
        time_to_ship: %i[feature_flags staged_validation contract_tests small_batches],
        resource_cost: %i[retry_redundancy hot_path_only observability async_queue],
        complexity: %i[observability adapter_layer feature_flags retry_redundancy],
        performance_drop: %i[async_queue hot_path_only caching staged_validation]
      }.freeze,
      maintainability: {
        dependency: %i[extract_minimum adapter_layer contract_tests small_batches],
        performance_drop: %i[hot_path_only caching adapter_layer observability],
        time_to_ship: %i[small_batches feature_flags staged_validation adapter_layer],
        complexity: %i[adapter_layer extract_minimum small_batches observability]
      }.freeze,
      scalability: {
        resource_cost: %i[horizontal_scaling async_queue caching ttl_invalidation],
        consistency: %i[async_queue ttl_invalidation observability contract_tests],
        complexity: %i[adapter_layer horizontal_scaling observability feature_flags],
        dependency: %i[adapter_layer extract_minimum contract_tests horizontal_scaling]
      }.freeze
    }.freeze

    module_function

    # Adım 2 seçenekleri: 5 problem + none (sıralı Hash: Symbol → Entry)
    def problem_options
      with_none(PROBLEMS, :problem)
    end

    # Adım 3a seçenekleri: problemin 4 çelişkisi + none
    def contradiction_options(problem)
      keys = MATRIX.fetch(problem).keys
      with_none(CONTRADICTIONS.slice(*keys), :contradiction)
    end

    # Adım 3b seçenekleri: matris hücresindeki 4 aday + none
    def solution_options(problem, contradiction)
      keys = MATRIX.fetch(problem).fetch(contradiction)
      with_none(SOLUTIONS.slice(*keys), :solution)
    end

    def with_none(entries, kind)
      entries.merge(none: NONE.fetch(kind)).freeze
    end
  end
end
