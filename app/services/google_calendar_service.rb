class GoogleCalendarService
  SCOPES = ["https://www.googleapis.com/auth/calendar"].freeze
  GOOGLE_AUTHORIZATION_ERRORS = [Google::Apis::AuthorizationError, Signet::AuthorizationError].freeze

  def initialize(user)
    @user = user
  end

  def list_events(max_results: 20, time_min: nil, time_max: nil)
    return [] unless @user.google_calendar_connected?

    service = build_service
    time_min ||= Time.zone.now.iso8601
    response = service.list_events(
      "primary",
      max_results: max_results,
      single_events: true,
      order_by: "startTime",
      time_min: time_min,
      time_max: time_max
    )
    response.items
  rescue *GOOGLE_AUTHORIZATION_ERRORS => e
    handle_authorization_error(e)
    nil
  rescue Google::Apis::ClientError => e
    Rails.logger.warn("[GoogleCalendarService] list_events failed for user #{@user.id}: #{e.status_code} #{e.message}")
    nil
  end

  def create_event(summary:, start_time:, end_time:, description: nil, location: nil)
    return nil unless @user.google_calendar_connected?

    service = build_service
    event = Google::Apis::CalendarV3::Event.new(
      summary: summary,
      description: description,
      location: location,
      start: Google::Apis::CalendarV3::EventDateTime.new(
        date_time: to_google_datetime(start_time),
        time_zone: Time.zone.name
      ),
      end: Google::Apis::CalendarV3::EventDateTime.new(
        date_time: to_google_datetime(end_time),
        time_zone: Time.zone.name
      )
    )
    service.insert_event("primary", event)
  rescue *GOOGLE_AUTHORIZATION_ERRORS => e
    handle_authorization_error(e)
    nil
  rescue Google::Apis::ClientError => e
    Rails.logger.warn("[GoogleCalendarService] create_event failed: #{e.class}: #{e.message}")
    nil
  end

  def update_event(event_id, summary:, start_time:, end_time:, description: nil, location: nil)
    return nil unless @user.google_calendar_connected?

    service = build_service
    event = Google::Apis::CalendarV3::Event.new(
      summary: summary,
      description: description,
      location: location,
      start: Google::Apis::CalendarV3::EventDateTime.new(
        date_time: to_google_datetime(start_time),
        time_zone: Time.zone.name
      ),
      end: Google::Apis::CalendarV3::EventDateTime.new(
        date_time: to_google_datetime(end_time),
        time_zone: Time.zone.name
      )
    )
    service.update_event("primary", event_id, event)
  rescue *GOOGLE_AUTHORIZATION_ERRORS => e
    handle_authorization_error(e)
    nil
  rescue Google::Apis::ClientError => e
    # 404/410 -- the event was already deleted (or never existed) on the
    # Google side. Not our error to raise; the caller treats a nil return
    # the same as "nothing to update".
    Rails.logger.warn("[GoogleCalendarService] update_event(#{event_id}) failed: #{e.class}: #{e.message}")
    nil
  end

  def delete_event(event_id)
    return false unless @user.google_calendar_connected?

    service = build_service
    service.delete_event("primary", event_id)
    true
  rescue *GOOGLE_AUTHORIZATION_ERRORS => e
    handle_authorization_error(e)
    false
  rescue Google::Apis::ClientError => e
    # 404/410 -- already gone on the Google side. Treat as success: the
    # end state (event not on the calendar) is what the caller wants.
    Rails.logger.warn("[GoogleCalendarService] delete_event(#{event_id}) failed: #{e.class}: #{e.message}")
    true
  end

  private

  # An invalid_grant means the stored credentials are no longer usable;
  # keeping them makes every later sync fail the same way. Clear them so the
  # settings page offers a fresh Connect instead of a stale "connected" state.
  def handle_authorization_error(error)
    Rails.logger.warn("[GoogleCalendarService] authorization failed for user #{@user.id}: #{error.class}: #{error.message}")
    @user.clear_google_calendar_tokens!
  end

  # google-apis-calendar_v3's representer only formats a real DateTime as
  # RFC3339 -- handed an ActiveSupport::TimeWithZone or plain Time (what
  # CalendarEvent#starts_at/#ends_at and Time.zone.now return), it falls
  # back to a bare #to_s ("2026-09-19 14:00:15 UTC"), which Google Calendar
  # rejects outright with an opaque "400 Bad Request" and no field-level
  # detail. Normalize to DateTime before it ever reaches the representer.
  def to_google_datetime(time)
    time.respond_to?(:to_datetime) ? time.to_datetime : time
  end

  def build_service
    @user.refresh_google_token_if_needed!
    service = Google::Apis::CalendarV3::CalendarService.new
    service.client_options.application_name = "Season"
    service.authorization = auth_client
    service
  end

  def auth_client
    Signet::OAuth2::Client.new(
      client_id: ENV["GOOGLE_CLIENT_ID"],
      client_secret: ENV["GOOGLE_CLIENT_SECRET"],
      token_credential_uri: "https://oauth2.googleapis.com/token",
      access_token: @user.google_access_token,
      refresh_token: @user.google_refresh_token,
      expires_at: @user.google_token_expires_at&.to_i
    )
  end
end
