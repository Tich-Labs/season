# frozen_string_literal: true

# Feature switch for the weekly feedback email to the external inbox (privacy
# mitigation, ADR-001 / HEALTH-DATA-CONSENT-ASSESSMENT H-3). Suspended unless
# WEEKLY_FEEDBACK_EMAIL_ENABLED is exactly "true". The response is still saved in-app.
module WeeklyFeedbackEmail
  def self.enabled? = ENV["WEEKLY_FEEDBACK_EMAIL_ENABLED"] == "true"
end
