# frozen_string_literal: true

require "test_helper"

# Regression coverage for sensitive OAuth values in application logs.
# All values below are synthetic (SYN-...). Nothing here is a real credential.
class OauthLogRedactionTest < ActionDispatch::IntegrationTest
  SENSITIVE = {
    "code" => "SYN-AUTHZ-CODE",
    "state" => "SYN-STATE",
    "nonce" => "SYN-NONCE",
    "id_token" => "SYN-ID-TOKEN",
    "access_token" => "SYN-ACCESS-TOKEN",
    "refresh_token" => "SYN-REFRESH-TOKEN",
    "client_secret" => "SYN-CLIENT-SECRET",
    "code_verifier" => "SYN-PKCE-VERIFIER",
    "ticket" => "SYN-LOGIN-TICKET",
    "verifier" => "SYN-VERIFIER",
    "signed_request" => "SYN-SIGNED-REQUEST",
    "assertion" => "SYN-ASSERTION"
  }.freeze

  def parameter_filter
    ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
  end

  test "every OAuth secret-bearing parameter is filtered from logged params" do
    filtered = parameter_filter.filter(SENSITIVE)

    SENSITIVE.each_key do |key|
      assert_equal "[FILTERED]", filtered[key], "#{key} must be filtered"
    end
  end

  test "ordinary parameters are left readable for debugging" do
    filtered = parameter_filter.filter("locale" => "de", "controller" => "sessions")

    assert_equal "de", filtered["locale"]
    assert_equal "sessions", filtered["controller"]
  end

  test "the OAuth callback request line in the log contains no code or state values" do
    get "/users/auth/google_oauth2/callback",
      params: {code: SENSITIVE["code"], state: SENSITIVE["state"]}

    logged_path = ActionDispatch::Request.new(request.env).filtered_path

    assert_not_includes logged_path, SENSITIVE["code"]
    assert_not_includes logged_path, SENSITIVE["state"]
    assert_includes logged_path, "[FILTERED]"
  end

  test "the native handover request line in the log contains no ticket or verifier" do
    # Rails merges its env_config (including the parameter filter) into every request.
    env = Rails.application.env_config.merge(
      Rack::MockRequest.env_for(
        "http://www.example.com/native/handoff?ticket=#{SENSITIVE["ticket"]}&verifier=#{SENSITIVE["code_verifier"]}"
      )
    )

    logged_path = ActionDispatch::Request.new(env).filtered_path

    assert_not_includes logged_path, SENSITIVE["ticket"]
    assert_not_includes logged_path, SENSITIVE["code_verifier"]
  end

  test "Apple form_post callback body is filtered when logged" do
    post "/users/auth/apple/callback",
      params: {code: SENSITIVE["code"], state: SENSITIVE["state"], id_token: SENSITIVE["id_token"]}

    filtered = parameter_filter.filter(request.request_parameters)

    assert_not_includes filtered.values.join(" "), SENSITIVE["code"]
    assert_not_includes filtered.values.join(" "), SENSITIVE["id_token"]
  end

  test "ActiveRecord bind logging filters provider token columns" do
    attrs = User.filter_attributes.map(&:to_s)

    %w[google_access_token google_refresh_token].each do |column|
      assert attrs.any? { |f| column.include?(f) || f.include?(column) }, "#{column} must be filtered from SQL binds"
    end
  end

  test "the failure log records the origin path only, never its query string" do
    controller = Users::OmniauthCallbacksController.new

    safe = controller.send(:safe_origin, "https://seasonv2.onrender.com/session/new?ticket=#{SENSITIVE["ticket"]}")

    assert_equal "/session/new", safe
    assert_not_includes safe, SENSITIVE["ticket"]
  end

  test "safe_origin handles missing and malformed origins" do
    controller = Users::OmniauthCallbacksController.new

    assert_equal "-", controller.send(:safe_origin, nil)
    assert_equal "-", controller.send(:safe_origin, "")
    assert_equal "-", controller.send(:safe_origin, "http://[::bad")
  end
end
