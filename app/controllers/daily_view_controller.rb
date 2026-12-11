class DailyViewController < ApplicationController
  def show
    @date = if params[:date] == "today"
      Time.zone.today
    else
      (params[:date] ? Date.parse(params[:date]) : Time.zone.today)
    end

    if current_user.last_period_start
      calculator = CycleCalculatorService.new(current_user)
      @phase = calculator.phase_for_date(@date)
      @season = CycleCalculatorService::SEASON_NAMES[@phase]
      @cycle_day = calculator.current_cycle_day
      @content = CyclePhaseContent.for(@phase, current_user.language || "en", dietary_preference: current_user.food_preference || "") if @phase
    else
      @phase = nil
      @season = nil
      @cycle_day = nil
      @content = nil
    end

    @events = current_user.visible_calendar_events.where(date: @date).order(:start_time)
    @symptom_log = current_user.symptom_logs.find_by(date: @date)

    @week_dates = (0..6).map { |i| @date.beginning_of_week(:monday) + i.days }
    @all_day_events = @events.select { |e| e.start_time.nil? || (e.start_time.hour == 0 && e.start_time.min == 0 && e.end_time && e.end_time.hour == 23 && e.end_time.min == 59) }
    @timed_events = @events - @all_day_events
    @phase_colour = @phase ? CycleCalculatorService::PHASE_COLOURS[@phase] : "#933a35"
  end
end
