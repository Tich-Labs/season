require "test_helper"

class UserTest < ActiveSupport::TestCase
  def setup
    @alice = users(:alice)
  end

  # --- Validations ---

  test "is invalid without email" do
    user = User.new(email: "", password: "password123", name: "Test")
    assert_not user.valid?
    assert_includes user.errors[:email], "can't be blank"
  end

  test "is invalid with duplicate email" do
    duplicate = User.new(
      email: @alice.email,
      password: "password123",
      name: "Duplicate"
    )
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:email], "has already been taken"
  end

  # --- Instance methods ---

  test "a provider identity can belong to only one account" do
    @alice.update_columns(google_uid: "g-shared")
    bob = users(:bob)
    bob.google_uid = "g-shared"

    assert_not bob.valid?
    assert_includes bob.errors[:google_uid], "has already been taken"
  end

  test "blank provider identities do not collide" do
    assert_nil @alice.google_uid
    bob = users(:bob)
    bob.google_uid = nil
    assert bob.valid?
  end

  test "disconnecting Google Calendar keeps the Google sign-in identity" do
    @alice.update_columns(
      google_uid: "g-alice",
      google_access_token: "access",
      google_refresh_token: "refresh",
      calendar_sync_level: "two_way"
    )

    @alice.clear_google_calendar_tokens!

    @alice.reload
    assert_equal "g-alice", @alice.google_uid
    assert_nil @alice.google_access_token
    assert_nil @alice.google_refresh_token
    assert_equal "off", @alice.calendar_sync_level
  end

  test "push to Google is allowed only for two-way sync" do
    @alice.update!(google_access_token: "access", google_refresh_token: "refresh", calendar_sync_level: "two_way")
    assert @alice.google_calendar_push_allowed?

    @alice.update!(calendar_sync_level: "one_way")
    assert_not @alice.google_calendar_push_allowed?

    @alice.update!(calendar_sync_level: "off")
    assert_not @alice.google_calendar_push_allowed?
  end

  test "first_name returns first word of full name" do
    assert_equal "Alice", @alice.first_name
  end

  test "first_name returns full name when single word" do
    @alice.name = "Mononymous"
    assert_equal "Mononymous", @alice.first_name
  end

  test "first_name returns nil when name is nil" do
    @alice.name = nil
    assert_nil @alice.first_name
  end

  # --- current_phase ---

  test "current_phase returns nil when last_period_start is not set" do
    user = User.create!(
      email: "no_period@example.com",
      password: "password123",
      name: "No Period"
    )
    assert_nil user.current_phase
  end

  test "current_phase returns a string when last_period_start is set" do
    @alice.last_period_start = 7.days.ago.to_date
    @alice.cycle_length = 28
    @alice.period_length = 5
    result = @alice.current_phase
    assert_kind_of String, result
    assert_includes %w[menstrual follicular ovulation luteal], result
  end

  # --- Associations cascade ---

  test "destroying user cascade-destroys symptom_logs" do
    user = User.create!(
      email: "cascade_test@example.com",
      password: "password123",
      name: "Cascade Test"
    )
    SymptomLog.create!(user: user, date: Time.zone.today)
    assert_difference "SymptomLog.count", -1 do
      user.destroy
    end
  end

  test "destroying user cascade-destroys streak" do
    user = User.create!(
      email: "cascade_streak@example.com",
      password: "password123",
      name: "Cascade Streak"
    )
    Streak.create!(user: user)
    assert_difference "Streak.count", -1 do
      user.destroy
    end
  end

  test "destroying user cascade-destroys calendar_events" do
    user = User.create!(
      email: "cascade_events@example.com",
      password: "password123",
      name: "Cascade Events"
    )
    CalendarEvent.create!(user: user, title: "Test event", date: Time.zone.today)
    assert_difference "CalendarEvent.count", -1 do
      user.destroy
    end
  end

  test "record_email_bounce! sets the type and timestamp" do
    user = users(:alice)
    user.record_email_bounce!("inbox_full")

    assert_equal "inbox_full", user.email_bounce_type
    assert_in_delta Time.current, user.email_bounced_at, 2.seconds
  end

  test "record_email_bounce! rejects an unrecognized type" do
    user = users(:alice)
    user.record_email_bounce!("some_made_up_type")

    assert_nil user.email_bounce_type
  end

  test "recent_email_bounce_type returns nil when no bounce is on file" do
    assert_nil users(:alice).recent_email_bounce_type
  end

  test "recent_email_bounce_type returns the type within the relevance window" do
    user = users(:alice)
    user.record_email_bounce!("wrong_email")

    assert_equal "wrong_email", user.recent_email_bounce_type
  end

  test "recent_email_bounce_type returns nil once the bounce is older than the window" do
    user = users(:alice)
    user.record_email_bounce!("wrong_email")
    user.update!(email_bounced_at: 8.days.ago)

    assert_nil user.recent_email_bounce_type
  end

  test "clear_email_bounce! removes the type and timestamp" do
    user = users(:alice)
    user.record_email_bounce!("wrong_email")
    user.clear_email_bounce!

    assert_nil user.email_bounce_type
    assert_nil user.email_bounced_at
  end
end
