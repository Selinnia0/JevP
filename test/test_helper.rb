# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))
require "minitest/autorun"
require "stringio"
require "yenilik/game"
require_relative "support/fake_http"
require_relative "support/fake_decision_client"
