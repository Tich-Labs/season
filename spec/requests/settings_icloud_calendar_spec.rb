require "rails_helper"

RSpec.describe "Settings iCloud Calendar", type: :request do
  let(:user) { create(:user, :onboarded) }

  before do
    PolicyAcceptanceRecorder.call(
      user: user, language: "en", source: "email_registration", policy_version: Legal::Versions.current
    )
    post session_path, params: {email: user.email, password: "password123"}
  end

  describe "POST /settings/connect_icloud_calendar" do
    it "imports iCloud events on connect in import-only mode" do
      event = IcloudCalendarService::Event.new(uid: "shared-event", summary: "Sample event", starts_at: 1.day.from_now)
      create(:calendar_event, source: "icloud", icloud_event_id: event.uid)
      service = instance_double(IcloudCalendarService, list_events: [event])
      allow(IcloudCalendarService).to receive_messages(verify_credentials!: true, new: service)

      post connect_icloud_calendar_settings_path, params: {
        icloud_email: "me@icloud.com", icloud_app_password: "abcd-efgh-ijkl-mnop", direction: "one_way"
      }

      expect(response).to redirect_to(calendar_settings_path)
      expect(user.reload.icloud_email).to eq("me@icloud.com")
      expect(user.icloud_app_password).to eq("abcd-efgh-ijkl-mnop")
      expect(user.icloud_calendar_sync_level).to eq("one_way")
      expect(user.calendar_events.from_icloud.pluck(:icloud_event_id)).to eq([event.uid])
    end

    it "imports iCloud events on connect in two-way mode" do
      event = IcloudCalendarService::Event.new(uid: "two-way-event", summary: "Two way", starts_at: 1.day.from_now)
      service = instance_double(IcloudCalendarService, list_events: [event])
      allow(IcloudCalendarService).to receive_messages(verify_credentials!: true, new: service)

      post connect_icloud_calendar_settings_path, params: {
        icloud_email: "me@icloud.com", icloud_app_password: "abcd-efgh-ijkl-mnop", direction: "two_way"
      }

      expect(response).to redirect_to(calendar_settings_path)
      expect(user.reload.icloud_calendar_sync_level).to eq("two_way")
      expect(user.calendar_events.from_icloud.pluck(:icloud_event_id)).to eq([event.uid])
    end

    it "does not save anything and shows an alert when verification fails" do
      allow(IcloudCalendarService).to receive(:verify_credentials!).and_raise(IcloudCalendarService::AuthenticationError)

      post connect_icloud_calendar_settings_path, params: {icloud_email: "me@icloud.com", icloud_app_password: "wrong"}

      expect(response).to redirect_to(calendar_settings_path)
      follow_redirect!
      expect(response.body).to include(I18n.t("settings.calendar.icloud_failed", default: "Connection failed — check your Apple ID and app-specific password"))
      expect(user.reload.icloud_email).to be_nil
    end
  end

  describe "POST /settings/disconnect_icloud_calendar" do
    it "clears the stored credentials" do
      user.update!(icloud_email: "me@icloud.com", icloud_app_password: "abcd-efgh-ijkl-mnop")

      post disconnect_icloud_calendar_settings_path

      expect(user.reload.icloud_email).to be_nil
      expect(user.icloud_app_password).to be_nil
    end

    it "deletes Season-created copies from iCloud and clears the local reference" do
      user.update!(icloud_email: "me@icloud.com", icloud_app_password: "abcd-efgh-ijkl-mnop")
      ev = create(:calendar_event, user: user, source: "season", icloud_event_id: "season-copy-1")
      service = instance_double(IcloudCalendarService, delete_event: true)
      allow(IcloudCalendarService).to receive(:new).and_return(service)

      post disconnect_icloud_calendar_settings_path

      expect(service).to have_received(:delete_event).with("season-copy-1")
      expect(ev.reload.icloud_event_id).to be_nil
      expect(user.reload.icloud_email).to be_nil
      expect(user.icloud_app_password).to be_nil
    end
  end

  describe "POST /settings/sync_icloud_calendar" do
    it "imports new events, skipping ones already synced" do
      user.update!(icloud_email: "me@icloud.com", icloud_app_password: "abcd-efgh-ijkl-mnop")
      create(:calendar_event, user: user, icloud_event_id: "already-synced")

      events = [
        IcloudCalendarService::Event.new(uid: "already-synced", summary: "Old", starts_at: 1.day.from_now, ends_at: 1.day.from_now + 1.hour),
        IcloudCalendarService::Event.new(uid: "new-event", summary: "Team sync", starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour, location: "Zoom")
      ]
      icloud_service = instance_double(IcloudCalendarService, list_events: events)
      allow(IcloudCalendarService).to receive(:new).and_return(icloud_service)

      expect {
        post sync_icloud_calendar_settings_path
      }.to change(CalendarEvent, :count).by(1)

      imported = CalendarEvent.find_by(icloud_event_id: "new-event")
      expect(imported.title).to eq("Team sync")
      expect(imported.location).to eq("Zoom")
    end

    it "updates an existing imported event instead of duplicating it" do
      user.update!(icloud_email: "me@icloud.com", icloud_app_password: "abcd-efgh-ijkl-mnop")
      create(:calendar_event, user: user, source: "icloud", icloud_event_id: "existing", title: "Old title")

      events = [
        IcloudCalendarService::Event.new(uid: "existing", summary: "New title", starts_at: 1.day.from_now, ends_at: 1.day.from_now + 1.hour)
      ]
      icloud_service = instance_double(IcloudCalendarService, list_events: events)
      allow(IcloudCalendarService).to receive(:new).and_return(icloud_service)

      expect {
        post sync_icloud_calendar_settings_path
      }.not_to change(CalendarEvent, :count)

      expect(user.calendar_events.find_by(icloud_event_id: "existing").title).to eq("New title")
    end
  end
end
