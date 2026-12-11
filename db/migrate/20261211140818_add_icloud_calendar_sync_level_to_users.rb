class AddIcloudCalendarSyncLevelToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :icloud_calendar_sync_level, :string, default: "off", null: false
  end
end
