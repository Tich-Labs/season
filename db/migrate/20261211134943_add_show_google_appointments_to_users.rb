class AddShowGoogleAppointmentsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :show_google_appointments, :boolean, default: true, null: false
    add_column :users, :show_icloud_appointments, :boolean, default: true, null: false
  end
end
