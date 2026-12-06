# frozen_string_literal: true

# Ağa çıkmayan HTTP taşıyıcısı: kaydedilmiş yanıtı döndürür, gönderilen isteği saklar.
class FakeHttp
  Response = Data.define(:code, :body)
  Request = Data.define(:uri, :body, :headers)

  attr_reader :requests

  def initialize(code: 200, body: "{}", error: nil)
    @response = Response.new(code:, body:)
    @error = error
    @requests = []
  end

  def post(uri, body, headers)
    @requests << Request.new(uri:, body:, headers:)
    raise @error if @error

    @response
  end

  def last_payload
    JSON.parse(requests.last.body)
  end
end
