# frozen_string_literal: true

require_relative "test_helper"

class DecisionClientTest < Minitest::Test
  FIXTURE = File.read(File.expand_path("fixtures/decision_response.json", __dir__))

  def options
    Yenilik::Catalog.problem_options
  end

  def client(http, clock_values: [1_000, 1_182])
    clock = clock_values.each
    Yenilik::DecisionClient.new(api_key: "test-key", http:, clock: -> { clock.next })
  end

  def decide(c)
    c.decide(key: :problem, state: "Kullanıcı niyeti: review darboğaz", instructions: "Hangisi?", options:)
  end

  def test_builds_request_with_model_state_and_questions
    http = FakeHttp.new(body: FIXTURE)
    decide(client(http))

    payload = http.last_payload
    assert_equal "typesafe/jev-1.13", payload.fetch("model")
    assert_equal "Kullanıcı niyeti: review darboğaz", payload.fetch("state")
    question = payload.fetch("questions").fetch("problem")
    assert_equal "choice", question.fetch("type")
    assert_equal "Hangisi?", question.fetch("instructions")
    assert_equal %w[performance review_throughput reliability maintainability scalability none],
                 question.fetch("criteria").keys
    assert_equal "Yanıt süresi / performans", question.fetch("criteria").fetch("performance")

    request = http.requests.last
    assert_equal "https://openrouter.ai/api/alpha/decisions", request.uri.to_s
    assert_equal "Bearer test-key", request.headers.fetch("Authorization")
  end

  def test_parses_answer_into_decision_with_latency
    d = decide(client(FakeHttp.new(body: FIXTURE)))
    assert_predicate d, :answered?
    assert_equal :review_throughput, d.choice
    assert_in_delta 0.88, d.probability(:review_throughput)
    assert_in_delta 0.82, d.confidence
    assert_equal 182, d.latency_ms
    assert_in_delta 0.000019992, d.cost
    assert_equal %i[review_throughput reliability], d.ranked.first(2).map(&:first)
  end

  def test_real_clock_fills_latency
    c = Yenilik::DecisionClient.new(api_key: "k", http: FakeHttp.new(body: FIXTURE))
    d = decide(c)
    assert_kind_of Integer, d.latency_ms
    assert_operator d.latency_ms, :>=, 0
  end

  def test_missing_question_key_is_unanswered
    body = JSON.generate("model" => "m", "answers" => {}, "usage" => { "input_tokens" => 1, "output_tokens" => 0 })
    d = decide(client(FakeHttp.new(body:)))
    assert_equal :unanswered, d.status
  end

  def test_refusal_is_unanswered
    body = JSON.generate("model" => "m", "answers" => { "problem" => { "type" => "refusal" } }, "usage" => {})
    assert_equal :unanswered, decide(client(FakeHttp.new(body:))).status
  end

  def test_http_errors_raise_clear_messages
    { 401 => /API anahtarı geçersiz/, 402 => /kredi/, 429 => /Hız sınırı/, 503 => /geçici/, 418 => /418/ }.each do |code, message|
      http = FakeHttp.new(code:, body: '{"error":{"message":"detay burada"}}')
      error = assert_raises(Yenilik::DecisionClient::Error) { decide(client(http)) }
      assert_match message, error.message
      assert_match(/detay burada/, error.message)
    end
  end

  def test_invalid_json_and_missing_answers_raise
    assert_raises(Yenilik::DecisionClient::Error) { decide(client(FakeHttp.new(body: "<html>"))) }
    assert_raises(Yenilik::DecisionClient::Error) { decide(client(FakeHttp.new(body: '{"model":"m"}'))) }
  end

  def test_network_errors_raise_clear_message
    http = FakeHttp.new(error: SocketError.new("getaddrinfo failed"))
    error = assert_raises(Yenilik::DecisionClient::Error) { decide(client(http)) }
    assert_match(/ulaşılamadı/, error.message)
  end

  def test_empty_api_key_rejected
    assert_raises(ArgumentError) { Yenilik::DecisionClient.new(api_key: " ", http: FakeHttp.new) }
  end
end
