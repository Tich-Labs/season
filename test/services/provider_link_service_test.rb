# frozen_string_literal: true

require "test_helper"

class ProviderLinkServiceTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
    @bob = users(:bob)
    @alice.update_columns(google_uid: nil, apple_uid: nil, facebook_uid: nil)
    @bob.update_columns(google_uid: nil, apple_uid: nil, facebook_uid: nil)
  end

  def auth(uid, email: nil)
    OmniAuth::AuthHash.new(provider: "apple", uid: uid, info: {email: email})
  end

  def link(user: @alice, provider: "apple", uid: "a-new", email: nil)
    ProviderLinkService.call(user: user, provider: provider, auth: auth(uid, email: email))
  end

  test "links a provider identity to the signed-in account and persists it" do
    result = link(uid: "a-alice")

    assert_equal :linked, result.status
    assert result.success?
    assert_equal "a-alice", @alice.reload.apple_uid
  end

  test "matches on the provider identifier only: a relay address is not used and no account is merged" do
    user_count = User.count

    result = link(uid: "a-relay", email: "abc123@privaterelay.appleid.com")

    assert_equal :linked, result.status
    assert_equal "a-relay", @alice.reload.apple_uid
    assert_nil @bob.reload.apple_uid
    assert_equal user_count, User.count
  end

  test "linking never changes the password or the email" do
    password_hash = @alice.encrypted_password

    link(uid: "a-keep")

    @alice.reload
    assert_equal password_hash, @alice.encrypted_password
    assert_equal "alice@example.com", @alice.email
  end

  test "an identity already linked to this same account is a no-op" do
    @alice.update_columns(apple_uid: "a-same")

    result = link(uid: "a-same")

    assert_equal :already_linked, result.status
    assert result.success?
    assert_equal "a-same", @alice.reload.apple_uid
  end

  test "an identity belonging to another account is refused and neither account changes" do
    @bob.update_columns(apple_uid: "a-bob")

    result = link(uid: "a-bob")

    assert_equal :identity_in_use, result.status
    assert_not result.success?
    assert_nil @alice.reload.apple_uid
    assert_equal "a-bob", @bob.reload.apple_uid
  end

  test "an existing different identity for this provider is never replaced silently" do
    @alice.update_columns(apple_uid: "a-original")

    result = link(uid: "a-other")

    assert_equal :different_identity_linked, result.status
    assert_not result.success?
    assert_equal "a-original", @alice.reload.apple_uid
  end

  test "a missing identifier is refused" do
    result = link(uid: nil)

    assert_equal :identity_missing, result.status
    assert_nil @alice.reload.apple_uid
  end

  test "Google linking does not change Calendar tokens" do
    @alice.update_columns(google_access_token: "cal-access", google_refresh_token: "cal-refresh")

    ProviderLinkService.call(user: @alice, provider: "google_oauth2",
      auth: OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "g-alice", info: {}))

    @alice.reload
    assert_equal "g-alice", @alice.google_uid
    assert_equal "cal-access", @alice.google_access_token
    assert_equal "cal-refresh", @alice.google_refresh_token
  end

  test "unknown providers are a programming error" do
    assert_raises(ArgumentError) { link(provider: "myspace") }
  end
end
