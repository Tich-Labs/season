# frozen_string_literal: true

require "test_helper"

# Connect provider from Settings. Driven through the real OmniAuth request
# (origin=settings_link) and callback, with provider responses mocked.
class ProviderLinkTest < ActionDispatch::IntegrationTest
  CALLBACKS = {
    google_oauth2: "/users/auth/google_oauth2/callback",
    facebook: "/users/auth/facebook/callback",
    apple: "/users/auth/apple/callback"
  }.freeze

  UID_COLUMNS = {google_oauth2: :google_uid, facebook: :facebook_uid, apple: :apple_uid}.freeze

  setup do
    @alice = users(:alice)
    @bob = users(:bob)
    @alice.update_columns(google_uid: nil, apple_uid: nil, facebook_uid: nil)
    @bob.update_columns(google_uid: nil, apple_uid: nil, facebook_uid: nil)
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    %i[google_oauth2 facebook apple].each { |p| OmniAuth.config.mock_auth.delete(p) }
  end

  def mock_provider(provider, uid:, email: nil)
    OmniAuth.config.mock_auth[provider] = OmniAuth::AuthHash.new(
      provider: provider.to_s, uid: uid, info: {name: "Linked Person", email: email, email_verified: true}
    )
  end

  # Starts the link from Settings, then returns from the provider.
  def link_from_settings(provider, uid:, email: nil)
    post "/users/auth/#{provider}", params: {origin: "settings_link"}
    mock_provider(provider, uid: uid, email: email)
    get CALLBACKS.fetch(provider)
  end

  test "a recently signed-in user connects Google and returns to Settings" do
    sign_in_as(@alice)

    link_from_settings(:google_oauth2, uid: "g-alice", email: "other@example.com")

    assert_redirected_to edit_settings_path
    assert_equal "g-alice", @alice.reload.google_uid
    assert_equal 1, User.where(google_uid: "g-alice").count
  end

  test "Apple can be connected with a private relay address and no account is created or merged" do
    sign_in_as(@alice)
    user_count = User.count

    link_from_settings(:apple, uid: "a-relay-alice", email: "xyz@privaterelay.appleid.com")

    assert_redirected_to edit_settings_path
    assert_equal "a-relay-alice", @alice.reload.apple_uid
    assert_equal user_count, User.count
  end

  test "a signed-out visitor cannot link anything" do
    link_from_settings(:google_oauth2, uid: "g-anon")

    assert_redirected_to new_session_path
    assert_nil @alice.reload.google_uid
    assert_nil session[:user_id]
  end

  test "linking requires a recent authentication (15 minutes)" do
    sign_in_as(@alice)

    travel 16.minutes do
      link_from_settings(:google_oauth2, uid: "g-stale")
    end

    assert_redirected_to edit_settings_path
    assert_nil @alice.reload.google_uid
    assert_equal I18n.t("oauth.link.reauthenticate"), flash[:alert]
  end

  test "a user who has not accepted the current policy cannot link (gate applies to the destination)" do
    @alice.policy_acceptances.delete_all
    sign_in_as(@alice)

    link_from_settings(:google_oauth2, uid: "g-gated")

    assert_redirected_to "/policy/accept"
    assert_nil @alice.reload.google_uid
  end

  test "an identity belonging to another account is refused and both accounts are unchanged" do
    @bob.update_columns(google_uid: "g-bob")
    sign_in_as(@alice)

    link_from_settings(:google_oauth2, uid: "g-bob")

    assert_redirected_to edit_settings_path
    assert_nil @alice.reload.google_uid
    assert_equal "g-bob", @bob.reload.google_uid
    assert_equal I18n.t("oauth.link.identity_in_use"), flash[:alert]
  end

  test "an existing different identity for this provider is not replaced silently" do
    @alice.update_columns(google_uid: "g-original")
    sign_in_as(@alice)

    link_from_settings(:google_oauth2, uid: "g-replacement")

    assert_equal "g-original", @alice.reload.google_uid
    assert_equal I18n.t("oauth.link.different_identity_linked"), flash[:alert]
  end

  test "cancelling at the provider returns to Settings silently" do
    sign_in_as(@alice)
    post "/users/auth/google_oauth2", params: {origin: "settings_link"}
    OmniAuth.config.mock_auth[:google_oauth2] = :access_denied

    get CALLBACKS.fetch(:google_oauth2)

    assert_redirected_to edit_settings_path
    assert_nil flash[:alert]
    assert_nil @alice.reload.google_uid
  end

  test "the Settings page offers connect buttons that start the link, and shows connected methods" do
    @alice.update_columns(google_uid: "g-shown")
    sign_in_as(@alice)

    get edit_settings_path

    assert_response :success
    assert_select %(form[action="/users/auth/apple"] input[name="origin"][value="settings_link"])
    assert_select %(form[action="/users/auth/facebook"] input[name="origin"][value="settings_link"])
    assert_select %(form[action="/users/auth/google_oauth2"]), 0
    assert_select "[data-sign-in-method='google_oauth2'][data-connected='true']"
  end
end
