class CalendarEvent < ApplicationRecord
  belongs_to :user
  validates :title, :date, presence: true
  validates :source, inclusion: {in: %w[season google icloud]}
  scope :for_date, ->(date) { where(date: date) }
  scope :ordered, -> { order(:start_time) }
  scope :from_season, -> { where(source: "season") }
  scope :from_google, -> { where(source: "google") }
  scope :from_icloud, -> { where(source: "icloud") }

  def from_google?
    source == "google"
  end

  def from_icloud?
    source == "icloud"
  end

  def editable_in_season?(user)
    return true if source == "season"
    return user.google_calendar_push_allowed? if from_google?
    return user.icloud_calendar_push_allowed? if from_icloud?

    false
  end

  # Combines the date-only `date`/`end_date` columns with the time-only
  # `start_time`/`end_time` columns into real timestamps -- Google Calendar
  # (and anything else that needs a single instant) wants one datetime, not
  # a separate date + time-of-day pair. Falls back to midnight on the date
  # when no time was set (e.g. an all-day-style entry).
  def starts_at
    combine(date, start_time)
  end

  def ends_at
    combine(end_date || date, end_time || start_time)
  end

  private

  def combine(on_date, at_time)
    return on_date&.to_time unless on_date && at_time
    Time.zone.local(on_date.year, on_date.month, on_date.day, at_time.hour, at_time.min, at_time.sec)
  end
end
