class IcloudCalendarPushJob < ApplicationJob
  queue_as :default

  def perform(action, user_id:, calendar_event_id: nil, icloud_event_id: nil)
    user = User.find_by(id: user_id)
    return unless user&.icloud_connected?
    return unless user.icloud_calendar_push_allowed?

    service = IcloudCalendarService.new(user)

    case action.to_s
    when "create" then push_create(service, calendar_event_id)
    when "update" then push_update(service, calendar_event_id)
    when "delete" then service.delete_event(icloud_event_id) if icloud_event_id.present?
    end
  rescue => e
    Rails.logger.error("[IcloudCalendarPushJob] #{action} failed for user #{user_id}: #{e.class}: #{e.message}")
  end

  private

  def push_create(service, calendar_event_id)
    event = CalendarEvent.find_by(id: calendar_event_id)
    return unless event && event.icloud_event_id.blank?

    created_id = service.create_event(**attrs_for(event))
    event.update!(icloud_event_id: created_id) if created_id.present?
  end

  def push_update(service, calendar_event_id)
    event = CalendarEvent.find_by(id: calendar_event_id)
    return unless event

    if event.icloud_event_id.present?
      service.update_event(event.icloud_event_id, **attrs_for(event))
    else
      created_id = service.create_event(**attrs_for(event))
      event.update!(icloud_event_id: created_id) if created_id.present?
    end
  end

  def attrs_for(event)
    {
      summary: event.title,
      start_time: event.starts_at,
      end_time: event.ends_at,
      description: event.notes,
      location: event.location
    }
  end
end
