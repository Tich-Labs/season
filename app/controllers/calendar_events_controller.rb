class CalendarEventsController < ApplicationController
  before_action :set_event, only: [:show, :edit, :update, :destroy]
  after_action :verify_authorized, only: [:show, :edit, :update, :destroy, :create]

  def index
    redirect_to forecast_path
  end

  def show
  end

  def new
    @event = current_user.calendar_events.build(
      date: params[:date] || Time.zone.today
    )
    authorize @event
    @period_ranges = period_ranges_json
    session[:appointment_return_to] = request.referer if request.referer.present?
  end

  def edit
    return redirect_read_only unless @event.editable_in_season?(current_user)
    @period_ranges = period_ranges_json
    session[:appointment_return_to] = request.referer if request.referer.present?
  end

  def create
    @event = current_user.calendar_events.build(event_params)
    authorize @event
    if @event.save
      push_to_google(:create, @event.id)
      push_to_icloud(:create, @event.id)
      redirect_to session.delete(:appointment_return_to) || calendar_path(date: @event.date, appointment_scheduled: "1"), notice: t(".created")
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    return redirect_read_only unless @event.editable_in_season?(current_user)
    if @event.update(event_params)
      push_to_google(:update, @event.id)
      push_to_icloud(:update, @event.id)
      redirect_to session.delete(:appointment_return_to) || forecast_path, notice: t(".updated")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    return redirect_read_only unless @event.editable_in_season?(current_user)
    google_event_id = @event.google_event_id
    icloud_event_id = @event.icloud_event_id
    @event.destroy
    push_to_google(:delete, nil, google_event_id: google_event_id) if google_event_id.present?
    push_to_icloud(:delete, nil, icloud_event_id: icloud_event_id) if icloud_event_id.present?
    redirect_to session.delete(:appointment_return_to) || forecast_path, notice: t(".deleted")
  end

  private

  # The other half of "Sync now" (Google -> Season): push a Season-side
  # create/edit/delete back to the user's connected Google Calendar. A
  # no-op for anyone who hasn't connected Google Calendar. See
  # GoogleCalendarPushJob for why this runs in the background.
  def push_to_google(action, calendar_event_id, google_event_id: nil)
    return unless current_user.google_calendar_connected?
    return unless current_user.google_calendar_push_allowed?

    GoogleCalendarPushJob.perform_later(action, user_id: current_user.id, calendar_event_id: calendar_event_id, google_event_id: google_event_id)
  end

  def push_to_icloud(action, calendar_event_id, icloud_event_id: nil)
    return unless current_user.icloud_connected?
    return unless current_user.icloud_calendar_push_allowed?

    IcloudCalendarPushJob.perform_later(action, user_id: current_user.id, calendar_event_id: calendar_event_id, icloud_event_id: icloud_event_id)
  end

  def set_event
    @event = current_user.visible_calendar_events.find(params[:id])
    authorize @event
  end

  def imported_event?
    @event.source != "season"
  end

  def redirect_read_only
    redirect_to session.delete(:appointment_return_to) || forecast_path, alert: t("calendar.appointments.read_only")
  end

  def event_params
    params.expect(
      calendar_event: [:title, :date, :end_date, :start_time, :end_time, :category, :notes, :location, :guests, :reminder_minutes, :repeat_frequency]
    )
  end

  # [[start_date, end_date], ...] for the user's predicted period days, a
  # year out — used client-side to warn before scheduling on a period day.
  def period_ranges_json
    CycleCalculatorService.new(current_user)
      .period_ranges(from: Time.zone.today - 3.months, to: Time.zone.today + 1.year)
      .map { |start_date, end_date| [start_date.iso8601, end_date.iso8601] }
      .to_json
  end
end
