namespace :policy do
  desc "Link genuine beta terms consent to accounts. Dry run unless APPLY=1 (see docs/social-auth/MIGRATION-SAFETY.md)"
  task import_beta_acceptances: :environment do
    apply = ENV["APPLY"] == "1"
    result = PolicyAcceptanceBetaImport.call(apply: apply)
    puts "mode: #{apply ? "APPLY" : "dry run"}"
    puts "eligible beta terms consents: #{result.candidates.size}"
    puts "policy acceptance rows written: #{result.written}"
  end
end
