# frozen_string_literal: true

require "test_helper"

# Regression coverage for the app.season.vision beta domain: its bare root
# redirects into the /beta signup funnel, while the canonical app host keeps
# the normal auth-aware splash at "/".
class BetaDomainRedirectTest < ActionDispatch::IntegrationTest
  test "root on the beta subdomain redirects to /beta" do
    host! "app.season.vision"
    get "/"

    assert_response :redirect
    assert_redirected_to "/beta"
  end

  test "root on the canonical host does not redirect to /beta" do
    host! "seasonv2.onrender.com"
    get "/"

    assert_not_equal "/beta", response.headers["Location"]
  end
end
