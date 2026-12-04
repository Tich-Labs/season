# frozen_string_literal: true

# Links genuine beta-funnel terms consent (ConsentRecord, source of truth for the
# beta) to the matching account as PolicyAcceptance rows, so those users are not
# prompted again for the same version.
#
# - Dry run by default. Reports candidates only.
# - Eligible: the tester's LATEST terms consent is granted, is for the current
#   version, and the tester is linked to an account.
# - Never edits or deletes ConsentRecord rows. The import is append-only and
#   idempotent.
# - Legal decision required before apply: confirm the beta wording is the same
#   accepted Terms and Privacy Notice (version 1.0). See ADR-001 section 14.
class PolicyAcceptanceBetaImport
  Result = Data.define(:candidates, :written)

  def self.call(apply: false) = new(apply: apply).call

  def initialize(apply:)
    @apply = apply
  end

  def call
    candidates = eligible_consents
    written = @apply ? candidates.sum { |consent| import(consent) } : 0
    Result.new(candidates: candidates, written: written)
  end

  private

  def eligible_consents
    ConsentRecord
      .joins(:beta_tester)
      .where(consent_type: "terms", granted: true, doc_version: Legal::Versions.current)
      .where.not(beta_testers: {user_id: nil})
      .select { |consent| latest_terms_consent?(consent) }
  end

  def latest_terms_consent?(consent)
    ConsentRecord.latest_for(consent.beta_tester, "terms")&.id == consent.id
  end

  def import(consent)
    user = consent.beta_tester.user
    return 0 unless user

    PolicyAcceptance::POLICIES.sum do |policy|
      next 0 if user.policy_acceptances.exists?(policy: policy, version: consent.doc_version)

      user.policy_acceptances.create!(
        policy: policy,
        version: consent.doc_version,
        language: consent.language,
        content_sha256: consent.text_sha256,
        accepted_at: consent.created_at,
        source: "beta_ledger",
        source_consent_record: consent
      )
      1
    end
  end
end
