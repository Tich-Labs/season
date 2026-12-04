# Enforces one Season account per provider identity.
#
# Safety rules:
# - Never merges or deletes accounts. If duplicate identities exist, the
#   migration aborts and reports only counts, so they can be resolved by hand.
# - Partial unique indexes (WHERE uid IS NOT NULL), so accounts without that
#   provider are unaffected.
# - CONCURRENTLY, so the users table is not locked for writes on a live database.
#
# Before deploying, run the audit queries in docs/social-auth/MIGRATION-SAFETY.md (read-only).
class AddUniqueIndexesToUserProviderUids < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  COLUMNS = %w[google_uid facebook_uid apple_uid].freeze

  def up
    COLUMNS.each do |column|
      duplicates = duplicate_identity_count(column)
      if duplicates.positive?
        raise ActiveRecord::MigrationError,
          "Refusing to add unique index on users.#{column}: #{duplicates} duplicated identit#{(duplicates == 1) ? "y" : "ies"} found. " \
          "Resolve them manually (no automatic merge). See docs/social-auth/MIGRATION-SAFETY.md for the audit queries."
      end

      index = index_name_for(column)
      next if index_exists?(:users, column, name: index)

      add_index :users, column,
        unique: true,
        where: "#{column} IS NOT NULL",
        name: index,
        algorithm: :concurrently
    end
  end

  def down
    COLUMNS.each do |column|
      index = index_name_for(column)
      remove_index :users, name: index, algorithm: :concurrently if index_exists?(:users, column, name: index)
    end
  end

  private

  def duplicate_identity_count(column)
    connection.select_value(<<~SQL.squish).to_i
      SELECT COUNT(*) FROM (
        SELECT #{connection.quote_column_name(column)}
        FROM users
        WHERE #{connection.quote_column_name(column)} IS NOT NULL
        GROUP BY #{connection.quote_column_name(column)}
        HAVING COUNT(*) > 1
      ) duplicates
    SQL
  end

  def index_name_for(column)
    "index_users_on_#{column}_unique"
  end
end
