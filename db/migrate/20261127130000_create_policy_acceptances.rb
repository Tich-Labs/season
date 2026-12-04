# Append-only record of Terms acceptance and Privacy Notice acknowledgement.
#
# - No backfill: historical acceptance is not manufactured. Existing users are
#   prompted once by the policy gate.
# - No IP address or user agent (data minimisation).
# - One row per (user, policy, version). Health-data consent is NOT stored here;
#   it is a separate workstream (see docs/social-auth/HEALTH-DATA-CONSENT-ASSESSMENT.md).
class CreatePolicyAcceptances < ActiveRecord::Migration[8.1]
  def change
    create_table :policy_acceptances do |t|
      t.references :user, null: false, foreign_key: true
      t.string :policy, null: false
      t.string :version, null: false
      t.string :language, null: false
      t.string :content_sha256, null: false
      t.datetime :accepted_at, null: false
      t.string :source, null: false
      t.references :source_consent_record, foreign_key: {to_table: :consent_records}, null: true
      t.timestamps
    end

    add_index :policy_acceptances, [:user_id, :policy, :version],
      unique: true, name: "index_policy_acceptances_unique_per_policy_version"

    add_check_constraint :policy_acceptances, "policy IN ('terms', 'privacy')", name: "policy_acceptances_policy_check"
    add_check_constraint :policy_acceptances, "language IN ('en', 'de')", name: "policy_acceptances_language_check"
    add_check_constraint :policy_acceptances,
      "source IN ('email_registration', 'policy_gate', 'beta_ledger')", name: "policy_acceptances_source_check"
  end
end
