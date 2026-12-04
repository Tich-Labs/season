# Single-use login tickets for the native handover (ADR-001 section 4).
# Only the SHA-256 digest of a ticket is stored. Rows are never reused.
class CreateNativeLoginTickets < ActiveRecord::Migration[8.1]
  def change
    create_table :native_login_tickets do |t|
      t.references :user, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.string :code_challenge, null: false
      t.datetime :expires_at, null: false
      t.datetime :used_at
      t.timestamps
    end

    add_index :native_login_tickets, :token_digest, unique: true
    add_index :native_login_tickets, :expires_at
  end
end
