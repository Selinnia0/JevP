# frozen_string_literal: true

module Yenilik
  # Gem kullanmadan ANSI renkleri. Kapalıyken metni olduğu gibi döndürür.
  class Palette
    CODES = { bold: 1, dim: 2, red: 31, green: 32, yellow: 33, blue: 34, magenta: 35, cyan: 36 }.freeze
    ANSI_PATTERN = /\e\[[0-9;]*m/

    def initialize(enabled:)
      @enabled = enabled
    end

    def paint(text, *styles)
      return text.to_s if !@enabled || styles.empty?

      "\e[#{styles.map { |s| CODES.fetch(s) }.join(';')}m#{text}\e[0m"
    end

    def bold(text) = paint(text, :bold)
    def dim(text) = paint(text, :dim)
    def red(text) = paint(text, :red)
    def green(text) = paint(text, :green)
    def yellow(text) = paint(text, :yellow)
    def magenta(text) = paint(text, :magenta)
    def cyan(text) = paint(text, :cyan)

    def self.visible_length(text)
      text.gsub(ANSI_PATTERN, "").length
    end
  end
end
