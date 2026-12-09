# frozen_string_literal: true

require "test_helper"

class NativeSignInErrorsTest < ActiveSupport::TestCase
  test "a failed provider sign-in says what to do next" do
    message = NativeSignInErrors.alert_for("failed")
    assert_match(/try again/i, message)
    assert_match(/email/i, message, "the failure message should offer email sign-in as a fallback")
  end

  test "each known reason returns a localised message" do
    %w[failed unconfirmed email_in_use].each do |reason|
      assert_predicate NativeSignInErrors.alert_for(reason), :present?, "#{reason} needs a message"
    end
  end

  test "an unknown reason returns nothing, so query text can never reach the page" do
    assert_nil NativeSignInErrors.alert_for("<script>alert(1)</script>")
    assert_nil NativeSignInErrors.alert_for(nil)
  end
end
