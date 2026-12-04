require "test_helper"

class I18nTest < ActiveSupport::TestCase
  test "German appointment date range labels are translated" do
    I18n.with_locale(:de) do
      assert_equal "Von", I18n.t("calendar_events.form.from")
      assert_equal "Bis", I18n.t("calendar_events.form.to")
    end
  end

  # Critical authentication and policy copy must never fall back to English silently
  # (task 8). Spanish is a draft pending native-speaker review.
  AUTH_KEYS = %w[
    oauth.errors.authentication_failed oauth.errors.email_required oauth.errors.creation_failed
    oauth.errors.unconfirmed oauth.errors.email_in_use
    oauth.link.linked oauth.link.already_linked oauth.link.identity_in_use
    oauth.link.different_identity_linked oauth.link.identity_missing oauth.link.reauthenticate
    policy_acceptances.new.title policy_acceptances.new.body policy_acceptances.new.submit
    policy_acceptances.new.submitting policy_acceptances.new.account_deletion
    policy_acceptances.new.logout policy_acceptances.new.policy_changed
    native.sign_in.continue native.callback.return_to_app
    shared.social_auth.continue_with shared.toggle_password_visibility
    settings.sign_in_methods.title settings.sign_in_methods.connect settings.sign_in_methods.connected
    settings.sign_in_methods.not_connected settings.sign_in_methods.apple_relay
    devise.sessions.new.title devise.sessions.new.fast_lane devise.sessions.new.or_email
    devise.sessions.new.submit devise.sessions.new.forgot_password devise.sessions.new.no_account
    devise.sessions.new.email_placeholder devise.sessions.new.password_placeholder
    devise.registrations.new.title devise.registrations.new.subtitle devise.registrations.new.fast_lane
    devise.registrations.new.or_email devise.registrations.new.submit devise.registrations.new.terms_required
    devise.registrations.new.policy_changed devise.registrations.new.have_account
    devise.registrations.new.terms_html devise.registrations.new.email_placeholder
    devise.registrations.new.password_placeholder devise.registrations.new.confirm_password_placeholder
    sessions.new.errors.wrong_password sessions.new.errors.unconfirmed sessions.new.unrecognized_email
    sessions.new.please_try_again sessions.new.check_again_or_sign_up sessions.new.email_instead
    sessions.new.unconfirmed_hint_html sessions.new.resend_confirmation
    registrations.new.errors.already_registered registrations.new.errors.oops
    registrations.new.terms_link registrations.new.privacy_link
  ].freeze

  def lookup(locale, dotted)
    I18n.t(dotted, locale: locale, default: nil)
  end

  test "every critical authentication key exists in Spanish (no silent English fallback)" do
    missing = AUTH_KEYS.reject { |key| lookup(:es, key).is_a?(String) }
    assert_empty missing, "missing Spanish translations: #{missing.join(", ")}"
  end

  test "Spanish keys keep the same interpolation variables as English" do
    AUTH_KEYS.each do |key|
      en = lookup(:en, key)
      es = lookup(:es, key)
      next unless en.is_a?(String) && es.is_a?(String)

      assert_equal en.scan(/%\{(\w+)\}/).flatten.sort, es.scan(/%\{(\w+)\}/).flatten.sort,
        "#{key} must use the same placeholders in Spanish"
    end
  end
end
