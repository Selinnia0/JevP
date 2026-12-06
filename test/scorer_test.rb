# frozen_string_literal: true

require_relative "test_helper"

class ScorerTest < Minitest::Test
  ALLOWED = %i[caching ttl_invalidation hot_path_only parallelization none].freeze

  def decision(probabilities, choice: nil, confidence: 0.8, type: "choice")
    choice ||= probabilities.max_by { |_, p| p }.first
    answer = { "type" => type, "choice" => choice.to_s, "confidence" => confidence,
               "probabilities" => probabilities.transform_keys(&:to_s) }
    Yenilik::Decision.from_api(answer, allowed: ALLOWED, latency_ms: 150)
  end

  def dist
    { caching: 0.80, ttl_invalidation: 0.15, hot_path_only: 0.03, parallelization: 0.01, none: 0.01 }
  end

  def test_first_choice_no_penalty
    r = Yenilik::Scorer.score(decision(dist), :caching)
    assert_equal [:scored, 80, 0, 1], [r.status, r.points, r.penalty, r.rank]
  end

  def test_second_choice_penalty_two
    r = Yenilik::Scorer.score(decision(dist), :ttl_invalidation)
    assert_equal [:scored, 15, 2, 2], [r.status, r.points, r.penalty, r.rank]
  end

  def test_third_or_lower_penalty_five
    r = Yenilik::Scorer.score(decision(dist), :hot_path_only)
    assert_equal [3, 3, 5], [r.points, r.rank, r.penalty]
    assert_equal 5, Yenilik::Scorer.score(decision(dist), :parallelization).penalty
  end

  def test_order_of_probabilities_does_not_matter
    shuffled = dist.to_a.reverse.to_h
    assert_equal Yenilik::Scorer.score(decision(dist), :ttl_invalidation),
                 Yenilik::Scorer.score(decision(shuffled), :ttl_invalidation)
    assert_equal %i[caching ttl_invalidation], decision(shuffled).ranked.first(2).map(&:first)
  end

  def test_model_none_is_not_scored
    probs = { caching: 0.1, ttl_invalidation: 0.05, hot_path_only: 0.03, parallelization: 0.02, none: 0.8 }
    r = Yenilik::Scorer.score(decision(probs), :caching)
    assert_equal :model_none, r.status
    assert_equal [0, 0], [r.points, r.penalty]
    refute_predicate r, :scored?
  end

  def test_low_confidence_is_not_scored
    r = Yenilik::Scorer.score(decision(dist, confidence: 0.3), :caching)
    assert_equal :low_confidence, r.status
  end

  def test_threshold_boundary_is_scored
    r = Yenilik::Scorer.score(decision(dist, confidence: Yenilik::Scorer::CONFIDENCE_THRESHOLD), :caching)
    assert_equal :scored, r.status
  end

  def test_refusal_is_unanswered
    d = Yenilik::Decision.from_api({ "type" => "refusal" }, allowed: ALLOWED, latency_ms: 90)
    assert_equal :unanswered, d.status
    assert_equal :unanswered, Yenilik::Scorer.score(d, :caching).status
  end

  def test_missing_answer_and_unknown_option_are_unanswered
    missing = Yenilik::Decision.from_api(nil, allowed: ALLOWED, latency_ms: 90)
    unknown = Yenilik::Decision.from_api(
      { "type" => "choice", "choice" => "caching", "confidence" => 0.9,
        "probabilities" => { "caching" => 0.9, "quantum" => 0.1 } },
      allowed: ALLOWED, latency_ms: 90
    )
    wrong_type = Yenilik::Decision.from_api({ "type" => "score", "score" => 3 }, allowed: ALLOWED, latency_ms: 90)
    no_probs = Yenilik::Decision.from_api({ "type" => "choice", "choice" => "caching" }, allowed: ALLOWED, latency_ms: 90)
    [missing, unknown, wrong_type, no_probs].each do |d|
      assert_equal :unanswered, d.status
      assert_equal :unanswered, Yenilik::Scorer.score(d, :caching).status
    end
    assert_match(/quantum/, unknown.reason)
  end

  def test_badges
    s = Yenilik::Scorer
    scored = ->(penalty) { s::Result.new(status: :scored, points: 10, penalty:, rank: 1) }
    assert_equal "Altshuller'in Çırağı", s.badge([scored[0], scored[0]])
    assert_equal "Kalfa", s.badge([scored[2], scored[2]])
    assert_equal "Tekrar Dene", s.badge([scored[5]])
    assert_match(/Rozet yok/, s.badge([s.not_scored(:model_none)]))
  end
end
