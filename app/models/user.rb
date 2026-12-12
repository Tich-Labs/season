class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
    :recoverable, :rememberable, :validatable,
    :confirmable,
    :omniauthable, omniauth_providers: [:google_oauth2, :facebook, :apple]

  CALENDAR_SYNC_LEVELS = %w[off one_way export two_way].freeze
  CALENDAR_SYNC_DIRECTIONS = %w[one_way two_way].freeze
  validates :calendar_sync_level, inclusion: {in: CALENDAR_SYNC_LEVELS}
  validates :icloud_calendar_sync_level, inclusion: {in: CALENDAR_SYNC_LEVELS}

  validates :name, presence: true, if: :onboarding_completed?

  has_many :policy_acceptances, dependent: :delete_all
  has_many :native_login_tickets, dependent: :delete_all

  # True only when BOTH the terms and the privacy acknowledgement exist for the
  # given version. Health-data consent is deliberately not part of this check.
  def policy_accepted?(version = Legal::Versions.current)
    recorded = policy_acceptances.where(version: version).pluck(:policy)
    (PolicyAcceptance::POLICIES - recorded).empty?
  end

  # One Season account per provider identity. Backed by partial unique indexes
  # (see migration AddUniqueIndexesToUserProviderUids); this is the app-level guard.
  validates :google_uid, :facebook_uid, :apple_uid, uniqueness: true, allow_nil: true

  has_one_attached :avatar
  # accept="image/*" on the file input is a client-side hint only — nothing
  # stops a request posting straight to PATCH /settings/update_avatar with an
  # arbitrarily large or arbitrarily typed file. This is the actual gate.
  # Plain custom validation, not `validates :avatar, content_type: ..., size:
  # ...` — that syntax needs the active_storage_validations gem, which isn't
  # in the Gemfile.
  validate :avatar_content_type_and_size

  AVATAR_CONTENT_TYPES = ["image/png", "image/jpeg", "image/webp"].freeze
  AVATAR_MAX_SIZE = 5.megabytes
  has_many :cycle_entries, dependent: :destroy
  has_many :calendar_events, dependent: :destroy
  has_many :symptom_logs, dependent: :destroy
  has_many :superpower_logs, dependent: :destroy
  has_many :reminders, dependent: :destroy
  has_many :feedbacks, dependent: :destroy
  has_many :weekly_feedback_responses, dependent: :destroy
  has_many :user_consents, dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy
  has_many :period_starts, dependent: :destroy

  store_accessor :notification_preferences,
    :in_app_new_appt_synced, :in_app_tracking_reminder, :in_app_new_feedback,
    :in_app_app_updates, :in_app_appointments,
    :push_new_appt_synced, :push_tracking_reminder, :push_new_feedback,
    :push_app_updates, :push_appointments
  has_many :webauthn_credentials, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_one :streak, dependent: :destroy

  # The beta funnel signup this account maps back to (matched by email), so
  # admin can see a tester's app usage and feedback.
  has_one :beta_tester, inverse_of: :user, dependent: :nullify
  after_create_commit :link_beta_tester

  EMAIL_BOUNCE_TYPES = %w[wrong_email inbox_full].freeze

  # A bounce only means anything for a little while -- an address that
  # bounced last month may well be fixed by now, and we don't want a stale
  # flag silently redirecting a since-recovered user to an error screen
  # forever.
  EMAIL_BOUNCE_RELEVANCE_WINDOW = 7.days

  # Called from the Resend bounce webhook (see Webhooks::ResendController) --
  # async, so this can land well after the request that triggered the send
  # has finished.
  def record_email_bounce!(type)
    return unless EMAIL_BOUNCE_TYPES.include?(type.to_s)
    update!(email_bounce_type: type.to_s, email_bounced_at: Time.current)
  end

  def clear_email_bounce!
    update!(email_bounce_type: nil, email_bounced_at: nil)
  end

  # nil unless there's a bounce on file recent enough to still be worth
  # acting on.
  def recent_email_bounce_type
    return nil if email_bounce_type.blank? || email_bounced_at.blank?
    return nil if email_bounced_at < EMAIL_BOUNCE_RELEVANCE_WINDOW.ago
    email_bounce_type
  end

  def current_feedback_week
    return nil if created_at.nil?
    week = ((Time.current - created_at) / 7.days).ceil.clamp(1, 8)
    (week > 8) ? nil : week
  end

  def self.ransackable_attributes(auth_object = nil)
    %w[created_at onboarding_completed language public_id secret_tester]
  end

  def self.ransackable_associations(auth_object = nil)
    []
  end

  # Required fields per onboarding step. Steps with a "skip" option
  # (3, 5, 7, 8, 9) are intentionally omitted — users may legitimately leave those nil.
  REQUIRED_ONBOARDING_STEPS = {
    1 => ->(u) { u.name.present? },
    2 => ->(u) { u.birthday.present? },
    4 => ->(u) { !u.has_regular_cycle.nil? },
    6 => ->(u) { !u.uses_hormonal_birth_control.nil? },
    10 => ->(u) { u.food_preference.present? }
  }.freeze

  # All 10 onboarding steps in sequence. Used for resume redirect on sign-in.
  # Step 3 covers both period start and end (a single date-range picker).
  ALL_ONBOARDING_STEPS = {
    1 => ->(u) { u.name.present? },
    2 => ->(u) { u.birthday.present? },
    3 => ->(u) { u.last_period_start.present? },
    4 => ->(u) { !u.has_regular_cycle.nil? },
    5 => ->(u) { u.cycle_length.present? },
    6 => ->(u) { !u.uses_hormonal_birth_control.nil? },
    7 => ->(u) { u.uses_hormonal_birth_control == true || !u.birth_control_reminder.nil? },
    8 => ->(u) { u.contraception_type.present? && u.contraception_type != "none" },
    9 => ->(u) { !u.cycle_stage_reminder.nil? },
    10 => ->(u) { u.food_preference.present? }
  }.freeze

  # Returns the first step number where data is still missing (in sequential
  # order), or nil if onboarding is already completed. Used to resume
  # onboarding after sign-in for users who haven't finished yet.
  def next_onboarding_step
    return nil if onboarding_completed?
    ALL_ONBOARDING_STEPS.find { |_step, check| !check.call(self) }&.first
  end

  # Returns the first step where REQUIRED data is missing, or nil when
  # all required fields are present. Used to check if user can access app.
  def first_incomplete_onboarding_step
    REQUIRED_ONBOARDING_STEPS.find { |_step, check| !check.call(self) }&.first
  end

  def profile_complete?
    first_incomplete_onboarding_step.nil?
  end

  def onboarding_completed?
    onboarding_completed == true
  end

  def current_phase
    return nil unless last_period_start || period_starts.any?
    CycleCalculatorService.new(self).current_phase
  end

  def current_cycle_day(date = Time.zone.today)
    return nil unless last_period_start || period_starts.any?
    CycleCalculatorService.new(self).cycle_day_for(date)
  end

  # True when `date` falls inside a tracked period (start date plus the user's
  # period_length). Used by Streak to treat missed days during menstruation as
  # rest days instead of streak-breakers.
  def menstruating_on?(date)
    date = date.to_date
    length = period_length.presence || 5
    starts = period_starts.map(&:started_on)
    starts << last_period_start if last_period_start
    starts.compact.uniq.any? { |start| date >= start && date < start + length.days }
  end

  def first_name
    name&.split&.first || name
  end

  def consent?(consent_type)
    user_consents.active.exists?(consent_type: consent_type)
  end

  def health_consent?
    consent?("health_data_processing")
  end

  def google_calendar_connected?
    google_access_token.present? && google_refresh_token.present?
  end

  def visible_calendar_events
    scope = calendar_events.none
    scope = scope.or(calendar_events.from_season) if show_appointments?
    scope = scope.or(calendar_events.from_google) if google_calendar_connected? && show_google_appointments?
    scope = scope.or(calendar_events.where.not(icloud_event_id: nil)) if icloud_connected? && show_icloud_appointments?
    scope
  end

  # One-way sync (import only) never pushes Season events back to Google.
  # `export` is kept for users on that legacy level; new connections only
  # ever choose one_way or two_way.
  def google_calendar_push_allowed?
    google_calendar_connected? && %w[export two_way].include?(calendar_sync_level)
  end

  def icloud_calendar_push_allowed?
    icloud_connected? && %w[export two_way].include?(icloud_calendar_sync_level)
  end

  # Remove Google copies created by Season (source: season with google_event_id)
  # on disconnect/account deletion per policy.
  def delete_google_copies_created_by_season!
    return true unless google_calendar_connected?
    service = GoogleCalendarService.new(self)
    calendar_events.from_season.where.not(google_event_id: nil).find_each do |ev|
      service.delete_event(ev.google_event_id)
    rescue => e
      Rails.logger.warn("[GoogleCalendar] delete season copy failed for event #{ev.id}: #{e.class}: #{e.message}")
    ensure
      ev.update(google_event_id: nil)
    end
    true
  rescue => e
    Rails.logger.warn("[GoogleCalendar] delete_google_copies_created_by_season! failed for user #{id}: #{e.message}")
    false
  end

  def clear_google_calendar_tokens!
    update!(
      google_access_token: nil,
      google_refresh_token: nil,
      google_token_expires_at: nil,
      google_calendar_email: nil,
      calendar_sync_level: "off"
    )
  end

  def revoke_google_token!
    token = google_access_token.presence || google_refresh_token
    return true if token.blank?
    uri = URI("https://oauth2.googleapis.com/revoke")
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
      req = Net::HTTP::Post.new(uri)
      req.set_form([["token", token]], "application/x-www-form-urlencoded")
      http.request(req)
    end
    res.is_a?(Net::HTTPSuccess)
  rescue => e
    Rails.logger.warn("[GoogleCalendar] token revoke failed: #{e.class}: #{e.message}")
    false
  end

  # No OAuth exists for iCloud Calendar (Sign in with Apple only covers
  # identity, never calendar data) -- the only way in is CalDAV over HTTP
  # Basic Auth with a user-generated app-specific password. Stored in
  # plaintext for now, matching google_access_token/google_refresh_token
  # above -- both are covered by the same deferred encryption follow-up
  # (needs Active Record Encryption keys added to credentials, see
  # docs/AUDIT-2026-08-15-SECURITY.md), not solved ad hoc for just one field.
  def icloud_connected?
    icloud_email.present? && icloud_app_password.present?
  end

  # Remove iCloud copies created by Season (source: season with icloud_event_id)
  # on disconnect/account deletion, mirroring delete_google_copies_created_by_season!.
  def delete_icloud_copies_created_by_season!
    return true unless icloud_connected?
    service = IcloudCalendarService.new(self)
    calendar_events.from_season.where.not(icloud_event_id: nil).find_each do |ev|
      service.delete_event(ev.icloud_event_id)
    rescue => e
      Rails.logger.warn("[IcloudCalendar] delete season copy failed for event #{ev.id}: #{e.class}: #{e.message}")
    ensure
      ev.update(icloud_event_id: nil)
    end
    true
  rescue => e
    Rails.logger.warn("[IcloudCalendar] delete_icloud_copies_created_by_season! failed for user #{id}: #{e.message}")
    false
  end

  def set_pin(raw)
    self.pin_digest = BCrypt::Password.create(raw)
    save!
  end

  def authenticate_pin(raw)
    return false if pin_digest.blank?
    BCrypt::Password.new(pin_digest) == raw
  end
  alias_method :verify_pin, :authenticate_pin

  def pin_set?
    pin_digest.present?
  end

  def remove_pin
    update!(pin_digest: nil)
  end

  def refresh_google_token_if_needed!
    return false unless google_calendar_connected?
    return false if google_token_expires_at.nil? || google_token_expires_at > 5.minutes.from_now

    client = Signet::OAuth2::Client.new(
      client_id: ENV["GOOGLE_CLIENT_ID"],
      client_secret: ENV["GOOGLE_CLIENT_SECRET"],
      token_credential_uri: "https://oauth2.googleapis.com/token",
      refresh_token: google_refresh_token
    )
    client.fetch_access_token!
    update!(
      google_access_token: client.access_token,
      google_token_expires_at: Time.zone.at(client.expires_at)
    )
    true
  rescue Signet::AuthorizationError => e
    Rails.logger.error "[Google Calendar] Token refresh failed: #{e.message}"
    false
  end

  # A short, deterministic fingerprint of the current password hash — embedded
  # in the persistent "remember me" cookie (Authentication#login) so that
  # changing your password invalidates that cookie wherever it's stored
  # (e.g. a lost/stolen device with no live session left, only this cookie)
  # without needing a separate revocable-token column or having to remember
  # to touch every password-changing controller individually: any update to
  # encrypted_password changes this automatically.
  def password_fingerprint
    Digest::SHA256.hexdigest(encrypted_password.to_s)[0, 16]
  end

  private

  def link_beta_tester
    BetaTester.link_to_user!(self)
  end

  def avatar_content_type_and_size
    return unless avatar.attached?

    unless avatar.content_type.in?(AVATAR_CONTENT_TYPES)
      errors.add(:avatar, "must be a PNG, JPEG, or WebP image")
    end
    if avatar.byte_size > AVATAR_MAX_SIZE
      errors.add(:avatar, "must be smaller than #{AVATAR_MAX_SIZE / 1.megabyte}MB")
    end
  end
end
