# frozen_string_literal: true

# One recorded acceptance (policy "terms") or acknowledgement (policy "privacy")
# of a published policy version. Append-only: rows cannot be updated or deleted
# through the model. Account deletion removes them with the user.
#
# These are NOT health-data consent. See Legal::Versions for the registry.
class PolicyAcceptance < ApplicationRecord
  POLICIES = %w[terms privacy].freeze
  LANGUAGES = %w[en de].freeze
  SOURCES = %w[email_registration policy_gate beta_ledger].freeze

  belongs_to :user
  belongs_to :source_consent_record, class_name: "ConsentRecord", optional: true

  validates :policy, inclusion: {in: POLICIES}
  validates :language, inclusion: {in: LANGUAGES}
  validates :source, inclusion: {in: SOURCES}
  validates :version, :content_sha256, :accepted_at, presence: true
  validates :version, uniqueness: {scope: [:user_id, :policy]}

  def readonly?
    persisted? || super
  end
end
