# frozen_string_literal: true

# Registry of published policy versions. The current version and the SHA-256
# digest of each served text (Legal::Content#body_sha256) are recorded here.
#
# Rules:
# - Changing any served Terms or Privacy text requires a new CURRENT version and
#   a new DIGESTS entry, plus a snapshot under docs/legal/versions/<version>/.
#   LegalVersionsTest fails until this is done, so text cannot change silently.
# - Old versions stay in DIGESTS and in docs/legal/versions/ for audit.
module Legal
  module Versions
    CURRENT = "1.1"

    DIGESTS = {
      "1.0" => {
        "terms" => {
          "en" => "b8a09d7c4970d25fab30cfbc59cd69a35fd2bf8b932f2083608a9ff6ae6cc843",
          "de" => "4b40d3aec4e88cdca2cfa3921b2cdfbff3212cc7582f4e527ce241af555cbb6f"
        },
        "privacy" => {
          "en" => "fbb49500631bcd620c038fd74950dce4de01239962413da0336e305ebc937e27",
          "de" => "6af526d63686a423e7c9a8a6157f54e6e949fcb625c62b2984e3de003d9ebe68"
        }
      },
      "1.1" => {
        "terms" => {
          "en" => "b8a09d7c4970d25fab30cfbc59cd69a35fd2bf8b932f2083608a9ff6ae6cc843",
          "de" => "4b40d3aec4e88cdca2cfa3921b2cdfbff3212cc7582f4e527ce241af555cbb6f"
        },
        "privacy" => {
          "en" => "1727a5cf4c6a4cc734c33ea0c07b41a171bd78455b1a2694dab79c2d82b89f03",
          "de" => "9ad3ef485b3ecbaf02a6fffb97228259763f239ea8dfaffbf8dd7acb372afa9d"
        }
      }
    }.freeze

    def self.current = CURRENT

    def self.known?(version) = DIGESTS.key?(version.to_s)

    def self.registered_digest(type:, locale:, version:)
      DIGESTS.dig(version.to_s, type.to_s, locale.to_s)
    end
  end
end
