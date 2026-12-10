allowed_hosts = [
  "app.season.vision",
  "seasonv2.onrender.com",
  "localhost",
  "127.0.0.1"
]
allowed_hosts += ENV.fetch("OMNIAUTH_ALLOWED_HOSTS", "").split(",").map(&:strip).reject(&:empty?)
allowed_hosts << "www.example.com" if Rails.env.test?
OmniAuth.config.allowed_hosts = allowed_hosts.uniq

# CSRF protection for the OAuth request phase is provided by
# omniauth-rails_csrf_protection (OmniAuth.config.request_validation_phase),
# which validates the Rails authenticity token with forgery protection ON.
#
# Do not add user-agent based exceptions here. A missing or invalid session or
# CSRF token must never disable an authentication control. Native WebView
# session handling is addressed architecturally (see docs/social-auth/ADR-001-native-authentication.md).
