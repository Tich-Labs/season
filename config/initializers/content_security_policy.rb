Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self, :https
    policy.font_src :self, :https, :data
    policy.img_src :self, :https, :data, :blob
    policy.object_src :none
    policy.script_src :self, :https, :unsafe_inline
    policy.style_src :self, :https, :unsafe_inline
    policy.connect_src :self, :https
    policy.frame_src :self, :https
    policy.media_src :self, :https
  end

  # One nonce per session, not per request. Turbo Drive navigates with fetch(),
  # which swaps in new inline <script> tags but does NOT update the document's
  # CSP header — so a per-request random nonce mismatches on every Turbo
  # navigation and the browser blocks the scripts. A value stored in the session
  # is stable across requests (and never empty, unlike `request.session.id`,
  # which is nil before the session loads and is regenerated on login).
  config.content_security_policy_nonce_generator = ->(request) do
    request.session[:csp_nonce] ||= SecureRandom.base64(16)
  end
  config.content_security_policy_nonce_directives = %w[script-src]
  config.content_security_policy_nonce_auto = true
  config.content_security_policy_report_only = false
end
