# frozen_string_literal: true

require "test_helper"

# Temporary privacy mitigations (3-P6). Independently reviewable and reversible.
# Weekly feedback emails carry the person's name, email and free text to an external
# inbox, so they are suspended by default (WEEKLY_FEEDBACK_EMAIL_ENABLED is not "true").
# Period reminder emails no longer show predicted dates. In-app data is unchanged.
class PrivacyMitigationsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @alice = users(:alice)
  end

  test "weekly feedback email is suspended by default" do
    assert_not WeeklyFeedbackEmail.enabled?
  end

  test "weekly feedback email can be re-enabled explicitly" do
    with_env("WEEKLY_FEEDBACK_EMAIL_ENABLED", "true") do
      assert WeeklyFeedbackEmail.enabled?
    end
  end

  test "a weekly feedback response is saved but no email is enqueued while suspended" do
    question = WeeklyFeedbackQuestion.create!(
      week_number: 1, question_text: "How are you?", question_type: "text_only", position: 1, active: true
    )

    assert_no_enqueued_jobs(only: ActionMailer::MailDeliveryJob) do
      assert_difference -> { WeeklyFeedbackResponse.count }, 1 do
        WeeklyFeedbackResponse.create!(user: @alice, weekly_feedback_question: question, response_text: "SYN-FREE-TEXT",
          week_number: 1, submission_batch_id: SecureRandom.uuid)
      end
    end
  end

  test "period reminder emails do not contain predicted dates (html)" do
    mail = ReminderMailer.period_reminder(@alice, "period_start")
    body = mail.html_part ? mail.html_part.body.to_s : mail.body.to_s

    assert_not_includes body, "predicted_date"
    assert_no_match(/\d{4}-\d{2}-\d{2}/, body)
    assert_no_match(/\b(January|February|March|April|May|June|July|August|September|October|November|December)\b/, body)
  end

  test "period reminder emails do not contain predicted dates (text)" do
    mail = ReminderMailer.period_reminder(@alice, "period_start")
    text = mail.text_part&.body.to_s

    assert_no_match(/\d{4}-\d{2}-\d{2}/, text)
  end

  private

  def with_env(key, value)
    original = ENV[key]
    ENV[key] = value
    yield
  ensure
    ENV[key] = original
  end
end
