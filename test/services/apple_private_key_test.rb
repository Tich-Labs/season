# frozen_string_literal: true

require "test_helper"

class ApplePrivateKeyTest < ActiveSupport::TestCase
  setup do
    @key = OpenSSL::PKey::EC.generate("prime256v1")
    @pem = @key.private_to_pem
  end

  test "returns nil for blank input" do
    assert_nil ApplePrivateKey.normalize(nil)
    assert_nil ApplePrivateKey.normalize("")
    assert_nil ApplePrivateKey.normalize("   \n  ")
  end

  test "accepts a PEM with real newlines unchanged" do
    assert_equal @pem, ApplePrivateKey.normalize(@pem)
  end

  test "converts escaped newlines (Render dashboard paste)" do
    assert_equal @pem, ApplePrivateKey.normalize(@pem.gsub("\n", "\\n"))
  end

  test "strips surrounding double quotes copied from .env.template" do
    quoted = "\"#{@pem.gsub("\n", "\\n")}\""
    assert_equal @pem, ApplePrivateKey.normalize(quoted)
  end

  test "strips surrounding single quotes" do
    quoted = "'#{@pem.gsub("\n", "\\n")}'"
    assert_equal @pem, ApplePrivateKey.normalize(quoted)
  end

  test "normalises CRLF line endings" do
    assert_equal @pem, ApplePrivateKey.normalize(@pem.gsub("\n", "\r\n"))
  end

  test "strips leading and trailing whitespace" do
    assert_equal @pem, ApplePrivateKey.normalize("  \n#{@pem}\n  ")
  end

  test "rebuilds a PEM whose newlines were flattened to spaces" do
    flattened = @pem.lines.map(&:strip).join(" ")
    assert_equal @pem, ApplePrivateKey.normalize(flattened)
  end

  test "every supported format yields a key OpenSSL can parse" do
    variants = [
      @pem,
      @pem.gsub("\n", "\\n"),
      "\"#{@pem.gsub("\n", "\\n")}\"",
      @pem.gsub("\n", "\r\n"),
      @pem.lines.map(&:strip).join(" ")
    ]
    variants.each do |variant|
      normalized = ApplePrivateKey.normalize(variant)
      assert_kind_of OpenSSL::PKey::EC, OpenSSL::PKey::EC.new(normalized), "failed for #{variant[0, 30].inspect}"
    end
  end

  test "valid? is true for a usable key and false for garbage" do
    assert ApplePrivateKey.valid?(@pem)
    assert_not ApplePrivateKey.valid?("not a key")
    assert_not ApplePrivateKey.valid?(nil)
  end

  test "valid? does not raise or expose key material for malformed input" do
    assert_not ApplePrivateKey.valid?("\"-----BEGIN PRIVATE KEY-----\\nabc")
  end

  test "configuration_error is nil when the variable is unset or usable" do
    assert_nil ApplePrivateKey.configuration_error(nil)
    assert_nil ApplePrivateKey.configuration_error("")
    assert_nil ApplePrivateKey.configuration_error("\"#{@pem.gsub("\n", "\\n")}\"")
  end

  test "configuration_error describes a malformed value without echoing key material" do
    secret_like = "-----BEGIN PRIVATE KEY-----\nSECRETMATERIAL\n-----END PRIVATE KEY-----"
    message = ApplePrivateKey.configuration_error(secret_like)
    assert_match(/APPLE_PRIVATE_KEY/, message)
    assert_no_match(/SECRETMATERIAL/, message)
  end

  test "reproduces the logged failure: unnormalised quoted PEM breaks the OmniAuth Apple client secret" do
    quoted = "\"#{@pem.gsub("\n", "\\n")}\""
    error = assert_raises(OpenSSL::PKey::PKeyError) do
      OpenSSL::PKey::EC.new(quoted.gsub("\\n", "\n"))
    end
    assert_match(/invalid curve name/, error.message)
  end

  test "OmniAuth Apple strategy builds a client secret from a normalised quoted env value" do
    raw = "\"#{@pem.gsub("\n", "\\n")}\""
    strategy = OmniAuth::Strategies::Apple.new(
      ->(_env) { [200, {}, []] },
      "com.example.signin", "",
      team_id: "TEAM123",
      key_id: "KEY123",
      pem: ApplePrivateKey.normalize(raw)
    )
    strategy.instance_variable_set(:@env, Rack::MockRequest.env_for("/users/auth/apple"))
    secret = strategy.send(:client_secret)
    assert_equal 3, secret.split(".").size, "expected a signed JWT"
  end
end
