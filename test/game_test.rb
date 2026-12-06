# frozen_string_literal: true

require_relative "test_helper"

class GameTest < Minitest::Test
  def answer(choice, probabilities, confidence: 0.8)
    { "type" => "choice", "choice" => choice, "confidence" => confidence,
      "probabilities" => probabilities }
  end

  def answers
    {
      problem: answer("performance", { "performance" => 0.85, "scalability" => 0.1, "reliability" => 0.02,
                                       "review_throughput" => 0.01, "maintainability" => 0.01, "none" => 0.01 }),
      contradiction: answer("resource_cost", { "resource_cost" => 0.7, "consistency" => 0.2,
                                               "complexity" => 0.05, "dependency" => 0.04, "none" => 0.01 }),
      solution: answer("caching", { "caching" => 0.80, "parallelization" => 0.15, "ttl_invalidation" => 0.03,
                                    "hot_path_only" => 0.01, "none" => 0.01 })
    }
  end

  def play(input_text, client: FakeDecisionClient.new(answers))
    output = StringIO.new
    status = Yenilik::Game.new(client:, input: StringIO.new(input_text), output:).run
    [status, output.string, client]
  end

  def test_full_round_prints_all_steps_in_report_card
    # niyet, problem=1 (performance), çelişki=1 (resource_cost), çözüm=4 (parallelization), yeni tur=h
    status, out, client = play("Uygulamam çok yavaş\n1\n1\n4\nh\n")

    assert_equal 0, status
    assert_match(/KARNE · Tur 1/, out)
    assert_match(/Niyet: "Uygulamam çok yavaş"/, out)
    assert_match(/Adım 2 · Problem: Model %85 Yanıt süresi \/ performans dedi .*→ 85 puan, 0 ceza · Jev 120 ms/, out)
    assert_match(/Adım 3a · Çelişki: .*→ 70 puan, 0 ceza/, out)
    assert_match(/Adım 3b · Çözüm: Model %80 Önbellekleme dedi \(2\. güçlü: %15 Paralelleştirme\)\. Sen Paralelleştirme dedin → 15 puan, 2 ceza/, out)
    assert_match(/Toplam:.* 170 puan · 2 ceza/, out)
    assert_match(/Rozet:.*Kalfa/, out)
    assert_match(/Hız notu/, out)
    assert_match(/Claude Opus 5/, out)
    assert_match(/Jev ms/, out)

    assert_equal %i[problem contradiction solution], client.calls.map { |c| c[:key] }
    assert_match(/Uygulamam çok yavaş/, client.calls.last[:state])
    assert_match(/Bellek \/ altyapı maliyeti artar/, client.calls.last[:state])
    assert_equal %i[caching ttl_invalidation hot_path_only parallelization none], client.calls.last[:options]
  end

  def test_empty_intent_and_invalid_choice_are_reasked
    _, out, = play("\n  \nYavaş\n9\nabc\n1\n1\n1\nh\n")
    assert_match(/Boş girdi kabul edilmiyor/, out)
    assert_match(/Geçersiz seçim/, out)
    assert_match(/KARNE · Tur 1/, out)
  end

  def test_user_none_on_problem_closes_round
    _, out, client = play("Kahve makinesi bozuk\n6\nh\n")
    assert_match(/Problem kümesinde yok, yeni niyet gir/, out)
    assert_equal [:problem], client.calls.map { |c| c[:key] }
    assert_match(/Adım 2 · Problem/, out)
  end

  def test_model_none_and_low_confidence_hand_over_to_human
    data = answers.merge(
      problem: answer("none", { "none" => 0.7, "performance" => 0.3, "scalability" => 0, "reliability" => 0,
                                "review_throughput" => 0, "maintainability" => 0 }),
      contradiction: answer("resource_cost", { "resource_cost" => 0.4, "consistency" => 0.35,
                                               "complexity" => 0.2, "dependency" => 0.04, "none" => 0.01 },
                            confidence: 0.2)
    )
    _, out, = play("Uygulamam yavaş\n1\n1\n1\nh\n", client: FakeDecisionClient.new(data))
    assert_match(/İNSANA DEVREDİLDİ — Model, seçeneklerin hiçbirinin niyete uymadığını düşünüyor/, out)
    assert_match(/İNSANA DEVREDİLDİ — Model kararsız \(confidence 0.20 < 0.50\)/, out)
    assert_match(/1\/3 adım puanlandı/, out)
  end

  def test_multiple_rounds_and_session_summary
    _, out, client = play("Yavaş\n1\n1\n1\ne\nReview darboğaz\n2\n1\n1\nh\n")
    assert_match(/KARNE · Tur 1/, out)
    assert_match(/KARNE · Tur 2/, out)
    assert_match(/OTURUM ÖZETİ \(2 tur\)/, out)
    assert_equal 6, client.calls.size
  end

  def test_api_error_stops_without_fallback
    failing = Class.new do
      def decide(**) = raise(Yenilik::DecisionClient::Error, "OpenRouter hesabında yeterli kredi yok (402).")
    end.new
    status, out, = play("Yavaş\n1\n", client: failing)
    assert_equal 1, status
    assert_match(/Hata: OpenRouter hesabında yeterli kredi yok \(402\)/, out)
    assert_match(/Rastgele ya da sabit bir cevaba düşülmedi/, out)
    refute_match(/KARNE/, out)
  end

  def test_closed_input_exits_gracefully
    status, out, = play("Yavaş\n")
    assert_equal 0, status
    assert_match(/Girdi kapandı/, out)
  end
end
