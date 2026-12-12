class SettingsController < ApplicationController
  GOOGLE_OAUTH_STATE_TTL = 10.minutes

  before_action :require_google_calendar_credentials,
    only: [:connect_google_calendar, :google_calendar_auth_url, :google_calendar_callback,
      :google_calendar_callback_native, :sync_google_calendar]

  skip_forgery_protection only: [:google_calendar_callback_native, :disconnect_google_calendar_native]

  allow_unauthenticated_access only: [:google_calendar_callback, :google_calendar_callback_native]
  skip_onboarding_requirement only: [:google_calendar_callback, :google_calendar_callback_native]
  allow_pin_bypass only: [:google_calendar_callback, :google_calendar_callback_native,
    :disconnect_google_calendar_native]

  def edit
    @user = current_user
  end

  def profile
    @user = current_user
  end

  SubscriptionData = Struct.new(:plan, :payment_method)
  CalendarSettings = Struct.new(:appointments, :tracking_reminder, :moonphases,
    :holidays, :kalenderwochen, :day_of_week, :keep_timezone)
  NotificationSettings = Struct.new(:cycle_reminder, :period_prediction, :ovulation_alert,
    :appointment_reminder, :newsletter, :push_notifications, :email_notifications, :reminder_time)

  def subscriptions
    @subscription = SubscriptionData.new(current_user.plan || "Freemium", "none")
  end

  def calendar
    @user = current_user
  end

  def update_calendar
    @user = current_user
    preferences = {}
    preferences[:show_appointments] = params[:show_appointments] == "1" if params.key?(:show_appointments)
    preferences[:show_google_appointments] = params[:show_google_appointments] == "1" if params.key?(:show_google_appointments)
    preferences[:show_icloud_appointments] = params[:show_icloud_appointments] == "1" if params.key?(:show_icloud_appointments)
    preferences[:show_tracked_days] = params[:show_tracked_days] == "1" if params.key?(:show_tracked_days)
    preferences[:show_moonphases] = params[:show_moonphases] == "1" if params.key?(:show_moonphases)
    preferences[:show_week_numbers] = params[:show_week_numbers] == "1" if params.key?(:show_week_numbers)
    preferences[:show_cycle_day_on_band] = params[:show_cycle_day_on_band] == "1" if params.key?(:show_cycle_day_on_band)
    preferences[:show_phases] = params[:show_phases] == "1" if params.key?(:show_phases)
    preferences[:show_prediction] = params[:show_prediction] == "1" if params.key?(:show_prediction)
    preferences[:show_forecast] = params[:show_forecast] == "1" if params.key?(:show_forecast)
    preferences[:show_superpowers] = params[:show_superpowers] == "1" if params.key?(:show_superpowers)
    preferences[:week_start_day] = params[:week_start_day] || "monday" if params.key?(:week_start_day)
    preferences[:hide_past_events] = params[:hide_past_events] == "1" if params.key?(:hide_past_events)
    if @user.update(preferences)
      redirect_to calendar_settings_path, notice: t("settings.calendar.saved", default: "Calendar preferences saved")
    else
      redirect_to calendar_settings_path, alert: t("settings.calendar.error", default: "Failed to save preferences")
    end
  end

  def notifications
    reminders = current_user.reminders.index_by(&:reminder_type)
    current_user.notification_preferences || {}
    @notifications = NotificationSettings.new(
      reminders["morning"]&.active || false,
      reminders["period_start"]&.active || false,
      reminders["pill"]&.active || false,
      false, # appointment_reminder
      reminders["supplement"]&.active || false,
      current_user.push_subscriptions.any?,
      reminders["in_app"]&.active || false,
      "09:00"
    )
  end

  def connect_google_calendar
    redirect_to google_authorization_url(user: current_user, direction: params[:direction]), allow_other_host: true
  end

  def google_calendar_auth_url
    render json: {auth_url: google_authorization_url(user: current_user, direction: params[:direction])}
  end

  def google_calendar_callback
    state_payload = verified_google_oauth_state(params[:state])
    oauth_user = state_payload && User.find_by(id: state_payload["user_id"])

    unless params[:code].present? && oauth_user
      redirect_to calendar_settings_path, alert: google_calendar_failure_message
      return
    end

    result = connect_google_calendar_for(user: oauth_user, code: params[:code], direction: state_payload["direction"])

    unless result.success? && oauth_user.reload.google_calendar_connected?
      redirect_to calendar_settings_path, alert: google_calendar_failure_message
      return
    end

    redirect_to calendar_settings_path,
      notice: google_calendar_success_message(result.imported)
  end

  def google_calendar_callback_native
    state_payload = verified_google_oauth_state(params[:state])
    oauth_user = state_payload && User.find_by(id: state_payload["user_id"])

    unless params[:code].present? && oauth_user
      return render_native_callback_error
    end

    result = connect_google_calendar_for(user: oauth_user, code: params[:code], direction: state_payload["direction"])

    unless result.success? && oauth_user.reload.google_calendar_connected?
      return render_native_callback_error
    end

    render json: {status: "ok", path: calendar_settings_path, notice: google_calendar_success_message(result.imported)}
  end

  def disconnect_google_calendar
    disconnect_google_calendar_for_current_user
  end

  def disconnect_google_calendar_native
    return head :forbidden unless native_app?

    disconnect_google_calendar_for_current_user
  end

  def sync_google_calendar
    imported =
      begin
        GoogleCalendarImportService.call(user: current_user)
      rescue => e
        Rails.logger.error("[GoogleCalendar] sync failed for user #{current_user.id}: #{e.class}: #{e.message}")
        redirect_to calendar_settings_path, alert: t("settings.calendar.google_failed", default: "Failed to connect Google Calendar")
        return
      end

    user = current_user.reload
    unless user.google_calendar_connected?
      redirect_to calendar_settings_path, alert: t("settings.calendar.google_reconnect_required", default: "Google Calendar needs to be reconnected")
      return
    end

    enqueue_google_backfill(user) if user.google_calendar_push_allowed?

    redirect_to calendar_settings_path, notice: t("settings.calendar.google_synced", count: imported, default: "Synced #{imported} events from Google Calendar")
  end

  def update_google_calendar_sync
    direction = params[:direction].presence_in(User::CALENDAR_SYNC_DIRECTIONS)
    if !current_user.google_calendar_connected? || direction.nil?
      head :unprocessable_content
      return
    end

    previous = current_user.calendar_sync_level
    current_user.update!(calendar_sync_level: direction)

    enqueue_google_backfill if direction == "two_way" && previous != "two_way"

    head :ok
  end

  def update_icloud_calendar_sync
    direction = params[:direction].presence_in(User::CALENDAR_SYNC_DIRECTIONS)
    if !current_user.icloud_connected? || direction.nil?
      head :unprocessable_content
      return
    end

    previous = current_user.icloud_calendar_sync_level
    current_user.update!(icloud_calendar_sync_level: direction)

    enqueue_icloud_backfill if direction == "two_way" && previous != "two_way"

    head :ok
  end

  # No OAuth exists for iCloud Calendar -- this is a plain form submit
  # (Apple ID email + an app-specific password the user generates
  # themselves at appleid.apple.com), not a redirect dance like Google's.
  # Verify the credentials actually work before saving them, so a typo'd
  # password fails loudly here instead of silently on the first sync.
  def connect_icloud_calendar
    direction = params[:direction].presence_in(User::CALENDAR_SYNC_DIRECTIONS) || "one_way"
    email = params[:icloud_email].to_s.strip
    app_password = params[:icloud_app_password].to_s.strip
    stage = "credential verification"
    IcloudCalendarService.verify_credentials!(email, app_password)
    current_user.assign_attributes(
      icloud_email: email,
      icloud_app_password: app_password,
      icloud_calendar_sync_level: direction
    )
    stage = "initial import"
    events = fetch_icloud_events
    current_user.transaction do
      current_user.save!
      import_icloud_events(events) if events
    end
    redirect_to calendar_settings_path, notice: t("settings.calendar.icloud_connected", default: "Apple Calendar connected")
  rescue IcloudCalendarService::AuthenticationError => error
    Rails.logger.warn("[IcloudCalendar] connection failed during #{stage}: #{error.message}")
    redirect_to calendar_settings_path, alert: t("settings.calendar.icloud_failed", default: "Use an app-specific password (appleid.apple.com), not your Apple ID password")
  end

  def disconnect_icloud_calendar
    current_user.delete_icloud_copies_created_by_season!
    current_user.update!(icloud_email: nil, icloud_app_password: nil, icloud_calendar_sync_level: "off")
    redirect_to calendar_settings_path, notice: t("settings.calendar.icloud_disconnected", default: "Apple Calendar disconnected")
  end

  # Import from Apple Calendar (and backfill Season -> Apple when two-way).
  def sync_icloud_calendar
    imported = import_icloud_events(fetch_icloud_events)
    enqueue_icloud_backfill if current_user.icloud_calendar_push_allowed?

    redirect_to calendar_settings_path, notice: t("settings.calendar.icloud_synced", count: imported, default: "Synced #{imported} events from Apple Calendar")
  rescue IcloudCalendarService::AuthenticationError
    redirect_to calendar_settings_path, alert: t("settings.calendar.icloud_failed", default: "Use an app-specific password (appleid.apple.com), not your Apple ID password")
  end

  KEY_TO_REMINDER = {
    "cycle_reminder" => ["morning", "09:00"],
    "period_prediction" => ["period_start", "00:00"],
    "ovulation_alert" => ["pill", "21:00"],
    "newsletter" => ["supplement", "18:00"],
    "email_notifications" => ["in_app", nil]
  }.freeze

  PREFERENCE_KEYS = %w[
    in_app_new_appt_synced in_app_tracking_reminder in_app_new_feedback
    in_app_app_updates in_app_appointments
    push_new_appt_synced push_tracking_reminder push_new_feedback
    push_app_updates push_appointments
  ].freeze

  def update_notifications
    KEY_TO_REMINDER.each do |key, (type, default_time)|
      next unless params.key?(key)

      active = ActiveModel::Type::Boolean.new.cast(params[key])
      reminder = current_user.reminders.find_or_initialize_by(reminder_type: type)
      reminder.active = active
      reminder.time ||= default_time if default_time
      reminder.save!
    end

    PREFERENCE_KEYS.each do |key|
      next unless params.key?(key)

      prefs = current_user.notification_preferences || {}
      prefs[key] = ActiveModel::Type::Boolean.new.cast(params[key])
      current_user.update!(notification_preferences: prefs)
    end

    render json: {success: true}
  end

  def update_avatar
    @user = current_user
    if params[:avatar_preset].present?
      # User selected a preset avatar
      preset = AvatarService.all.find { |p| p[:id] == params[:avatar_preset] }
      if preset
        @user.update(avatar_preset: params[:avatar_preset])
        @user.avatar.purge if @user.avatar.attached?
        @user.update(avatar_url: nil)
      end
    elsif params[:avatar].is_a?(ActionDispatch::Http::UploadedFile)
      # Also how a cropped photo arrives — avatar_crop_controller.js swaps a
      # canvas-exported File into this same file input before submitting, so
      # there's nothing crop-specific to do here; it's just a JPEG upload.
      #
      # `attach` on an already-persisted record (true here — current_user is
      # always persisted) saves the attachment immediately and unconditionally,
      # bypassing model validations entirely. valid?/save afterward correctly
      # *reports* an oversized/wrong-type file as invalid, but the bad blob is
      # already sitting in storage and attached by then regardless — it has to
      # be purged by hand on failure, or the User#avatar validation added
      # alongside this is just a report, not an actual gate.
      @user.avatar.attach(params[:avatar])
      if @user.valid?
        @user.update(avatar_preset: nil)
      else
        @user.avatar.purge
      end
    end
    # Pasting an image URL used to be a third option here (avatar_url) — the
    # picker no longer offers it, so this action no longer accepts one, even
    # if something still POSTs the param directly. Existing users who already
    # have avatar_url set keep displaying it fine (see User#avatar_url reads
    # across the views); only *setting a new one* this way is gone.
    # The avatar modal is opened from /settings/profile and from /tracking;
    # land the user back where they made the change, not always profile.
    safe_return = params[:return_to].in?([tracking_index_path, profile_settings_path]) ? params[:return_to] : nil
    redirect_to safe_return || profile_settings_path
  end

  def update_profile
    @user = current_user
    if params[:email].present? && params[:email] != @user.email
      unless @user.valid_password?(params[:current_password].to_s)
        redirect_to profile_settings_path, alert: t(".invalid_password", default: "Current password is incorrect.")
        return
      end
      @user.update(email: params[:email])
      redirect_to profile_settings_path, notice: t(".confirmation_sent")
    elsif params[:name].present? || params[:cycle_length].present? || params[:period_length].present?
      updates = {}
      updates[:name] = params[:name] if params[:name].present?
      updates[:cycle_length] = params[:cycle_length].to_i if params[:cycle_length].present?
      updates[:period_length] = params[:period_length].to_i if params[:period_length].present?
      @user.update(updates) if updates.any?
      redirect_to profile_settings_path, notice: t(".saved")
    else
      redirect_to profile_settings_path
    end
  end

  def update_password
    @user = current_user
    unless @user.valid_password?(params[:current_password].to_s)
      # Rendered inline inside the reopened password modal (see profile.html.erb),
      # not the top-of-page flash banner — that was easy to miss since this form
      # does a full page reload, closing the modal, with no error visible on it.
      redirect_to profile_settings_path, flash: {password_modal_error: t(".invalid_password")}
      return
    end

    if @user.update(password: params[:password], password_confirmation: params[:password_confirmation])
      # Re-issues the session + persistent cookie with a fingerprint of the
      # *new* password hash — without this, this device's own remember-me
      # cookie would go stale from the fingerprint check in
      # Authentication#user_from_remember_cookie the next time its session
      # expires, forcing an unnecessary re-login on the device that just
      # proved its identity by supplying the current password above.
      login(@user)
      redirect_to profile_settings_path, notice: t(".saved", default: "Password updated.")
    else
      message = if @user.errors[:password_confirmation].present?
        t(".passwords_not_identical", default: "New passwords are not identical, please try again")
      else
        @user.errors.full_messages.to_sentence
      end
      redirect_to profile_settings_path, flash: {password_modal_error: message}
    end
  end

  def update
    @user = current_user
    if @user&.update(user_params)
      redirect_to edit_settings_path, notice: t(".saved")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def notification_morning
    @reminder = current_user.reminders.find_or_initialize_by(reminder_type: "morning")
  end

  def notification_period
    @start_reminder = current_user.reminders.find_or_initialize_by(reminder_type: "period_start")
    @end_reminder = current_user.reminders.find_or_initialize_by(reminder_type: "period_end")
  end

  def notification_birth_control
    @contraception = current_user.contraception_type.presence || "none"
    @reminder = current_user.reminders.find_or_initialize_by(reminder_type: "pill")
  end

  def save_morning_reminder
    save_single_reminder("morning", "09:00", notification_morning_settings_path, "morning_saved")
  end

  def save_period_reminder
    enabled = params[:enabled] == "1"
    advance = params[:advance_days].to_i.clamp(1, 7)
    ApplicationRecord.transaction do
      %w[period_start period_end].each do |type|
        r = current_user.reminders.find_or_initialize_by(reminder_type: type)
        r.active = enabled
        r.time = params["#{type}_time"].presence || "08:00"
        r.advance_days = advance
        r.save!
      end
    end
    redirect_to notification_period_settings_path, notice: t("settings.reminders.period_saved")
  end

  def save_birth_control_reminder
    save_single_reminder("pill", "21:00", notification_birth_control_settings_path, "birth_control_saved")
  end

  allow_pin_bypass only: [:pin, :update_pin, :remove_pin]

  def pin
    @user = current_user
  end

  def update_pin
    @user = current_user
    code = params[:pin].to_s
    if code.length < 4 || code.length > 6 || !code.match?(/\A\d+\z/)
      redirect_to pin_settings_path, alert: t("settings.pin.invalid", default: "Code must be 4-6 digits")
    elsif params[:pin_confirmation] != code
      redirect_to pin_settings_path, alert: t("settings.pin.mismatch", default: "Codes do not match")
    else
      @user.set_pin(code)
      mark_pin_verified!
      redirect_to profile_settings_path, notice: t("settings.pin.saved", default: "Access code saved")
    end
  end

  def remove_pin
    @user = current_user
    if @user.pin_set? && @user.verify_pin(params[:pin])
      @user.remove_pin
      session.delete(:pin_verified_at)
      redirect_to profile_settings_path, notice: t("settings.pin.removed", default: "Access code removed")
    else
      redirect_to profile_settings_path, alert: t("settings.pin.incorrect", default: "Incorrect code")
    end
  end

  def consent
    @consent_types = UserConsent::VALID_CONSENT_TYPES
  end

  FORM_CONSENT_TYPES = %w[health_data_processing symptom_tracking cycle_tracking menstrual_data].freeze

  def save_consents
    checked = (params[:consents]&.keys || []) & FORM_CONSENT_TYPES

    FORM_CONSENT_TYPES.each do |type|
      record = current_user.user_consents.find_or_initialize_by(consent_type: type)
      if checked.include?(type)
        record.grant!(request.remote_ip, request.user_agent)
      elsif record.persisted? && record.active?
        record.revoke!(request.remote_ip, request.user_agent)
      end
    end

    redirect_to "/settings/consent", notice: t("consent.saved")
  end

  private

  def disconnect_google_calendar_for_current_user
    begin
      current_user.delete_google_copies_created_by_season!
    rescue => e
      Rails.logger.warn("[GoogleCalendar] delete season copies during disconnect failed: #{e.message}")
    end
    begin
      current_user.revoke_google_token!
    rescue => e
      Rails.logger.warn("[GoogleCalendar] revoke during disconnect failed: #{e.message}")
    end
    current_user.clear_google_calendar_tokens!
    session.delete(:google_calendar_sync_direction)
    redirect_to calendar_settings_path, notice: t("settings.calendar.google_disconnected", default: "Google Calendar disconnected")
  end

  def enqueue_google_backfill(user = current_user)
    user.calendar_events.from_season.where(google_event_id: nil).find_each do |event|
      GoogleCalendarPushJob.perform_later("create", user_id: user.id, calendar_event_id: event.id)
    end
  end

  def fetch_icloud_events
    events = IcloudCalendarService.new(current_user).list_events(time_min: 3.months.ago, time_max: 3.months.from_now)
    raise IcloudCalendarService::AuthenticationError if events.nil?

    events
  end

  def import_icloud_events(events)
    imported = 0
    events.each do |event|
      next if event.starts_at.nil?
      next if event.uid.blank?

      existing = current_user.calendar_events.find_by(icloud_event_id: event.uid)
      attrs = {
        title: event.summary.presence || t("calendar.appointments.untitled"),
        date: event.starts_at.to_date,
        start_time: event.starts_at.strftime("%H:%M"),
        end_time: event.ends_at&.strftime("%H:%M")
      }

      if existing
        next unless existing.from_icloud?
        existing.update!(attrs)
        next
      end

      current_user.calendar_events.create!(
        attrs.merge(
          icloud_event_id: event.uid,
          source: "icloud",
          notes: event.description,
          location: event.location
        )
      )
      imported += 1
    end
    imported
  end

  def enqueue_icloud_backfill(user = current_user)
    user.calendar_events.from_season.where(icloud_event_id: nil).find_each do |event|
      IcloudCalendarPushJob.perform_later("create", user_id: user.id, calendar_event_id: event.id)
    end
  end

  def google_authorization_url(user:, direction:)
    direction = direction.presence_in(User::CALENDAR_SYNC_DIRECTIONS) || "one_way"
    state = google_oauth_state_for(user: user, direction: direction)

    build_google_oauth_client.authorization_uri(
      scope: "https://www.googleapis.com/auth/calendar",
      access_type: "offline",
      prompt: "consent",
      state: state,
      redirect_uri: google_calendar_callback_url
    ).to_s
  end

  def connect_google_calendar_for(user:, code:, direction:)
    GoogleCalendarConnectService.call(
      user: user,
      code: code,
      redirect_uri: google_calendar_callback_url,
      direction: direction
    )
  end

  def google_calendar_failure_message
    t("settings.calendar.google_failed", default: "Failed to connect Google Calendar")
  end

  def google_calendar_success_message(imported)
    t("settings.calendar.google_connected_and_synced", count: imported, default: "Google Calendar connected — #{imported} events imported")
  end

  def render_native_callback_error
    render json: {status: "error", path: calendar_settings_path, alert: google_calendar_failure_message},
      status: :unprocessable_content
  end

  def google_oauth_verifier
    ActiveSupport::MessageVerifier.new(
      Rails.application.key_generator.generate_key("google-calendar-oauth-state", 32),
      digest: "SHA256",
      serializer: JSON,
      url_safe: true
    )
  end

  def google_oauth_state_for(user:, direction:)
    google_oauth_verifier.generate({
      "user_id" => user.id,
      "direction" => direction,
      "expires_at" => GOOGLE_OAUTH_STATE_TTL.from_now.to_i
    })
  end

  def verified_google_oauth_state(state)
    payload = google_oauth_verifier.verified(state)
    return unless payload.is_a?(Hash)
    return if payload["expires_at"].to_i < Time.current.to_i

    payload
  rescue ActiveSupport::MessageVerifier::InvalidSignature
    nil
  end

  def save_single_reminder(type, default_time, redirect_path, notice_key)
    r = current_user.reminders.find_or_initialize_by(reminder_type: type)
    r.active = params[:enabled] == "1"
    r.time = params[:time].presence || default_time
    r.save!
    redirect_to redirect_path, notice: t("settings.reminders.#{notice_key}")
  end

  def user_params
    params.expect(user: [:name, :language, :cycle_length, :period_length, :contraception_type, :life_stage])
  end

  def require_google_calendar_credentials
    return if ENV["GOOGLE_CLIENT_ID"].present? && ENV["GOOGLE_CLIENT_SECRET"].present?

    redirect_to calendar_settings_path,
      alert: t("settings.calendar.google_failed", default: "Failed to connect Google Calendar")
  end

  def build_google_oauth_client
    Signet::OAuth2::Client.new(
      client_id: ENV["GOOGLE_CLIENT_ID"],
      client_secret: ENV["GOOGLE_CLIENT_SECRET"],
      authorization_uri: "https://accounts.google.com/o/oauth2/v2/auth",
      token_credential_uri: "https://oauth2.googleapis.com/token"
    )
  end

  # A fixed URI is required: preview deployments and the native WebView all
  # generate different request.base_url values, but Google only accepts the
  # redirect URI registered in the Cloud console.
  def google_calendar_callback_url
    canonical = "https://app.season.vision/settings/google_calendar_callback"
    return canonical if Rails.env.production?

    ENV["GOOGLE_CALENDAR_REDIRECT_URI"].presence || canonical
  end
end
