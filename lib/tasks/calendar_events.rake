namespace :calendar_events do
  desc "Backfill source=google for imported Google calendar events (dry-run; APPLY=1 to write)"
  task backfill_google_source: :environment do
    apply = ENV["APPLY"] == "1"
    include_push_users = ENV["INCLUDE_PUSH_USERS"] == "1"
    email = ENV["EMAIL"].presence

    scope = CalendarEvent.where(source: "season").where.not(google_event_id: nil)
    scope = scope.joins(:user).where(users: {email: email}) if email

    candidates = []
    skipped_push_users = 0

    scope.includes(:user).find_each do |event|
      if event.user.google_calendar_push_allowed? && !include_push_users
        skipped_push_users += 1
        next
      end
      candidates << event
    end

    puts "Google source backfill #{apply ? "APPLY" : "DRY RUN"}"
    puts "  candidates: #{candidates.size}"
    puts "  skipped (two-way/export push users): #{skipped_push_users}" unless include_push_users
    candidates.first(20).each do |event|
      puts "  - id=#{event.id} user=#{event.user.email} title=#{event.title.inspect} date=#{event.date} google_event_id=#{event.google_event_id}"
    end
    puts "  ... (#{candidates.size - 20} more)" if candidates.size > 20

    next unless apply

    # rubocop:disable Rails/SkipsModelValidations
    updated = CalendarEvent.where(id: candidates.map(&:id)).update_all(source: "google")
    # rubocop:enable Rails/SkipsModelValidations
    puts "  updated: #{updated}"
  end
end
