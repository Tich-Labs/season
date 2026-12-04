# frozen_string_literal: true

require "test_helper"

# Guards the policy registry: any edit to the served Terms or Privacy text must
# come with a new registered version, and historical versions stay retrievable.
class LegalVersionsTest < ActiveSupport::TestCase
  TYPES = %w[terms privacy].freeze
  LOCALES = %w[en de].freeze

  test "the current version has a registered digest for every type and locale" do
    TYPES.product(LOCALES).each do |type, locale|
      assert Legal::Versions.registered_digest(type: type, locale: locale, version: Legal::Versions.current).present?,
        "missing digest for #{type}/#{locale}"
    end
  end

  test "served content matches the registered digest (edits require a new version)" do
    TYPES.product(LOCALES).each do |type, locale|
      served = Legal::Content.find(type: type, locale: locale).body_sha256
      registered = Legal::Versions.registered_digest(type: type, locale: locale, version: Legal::Versions.current)
      assert_equal registered, served, "#{type}/#{locale} changed without a new policy version"
    end
  end

  test "historical snapshot of the current version is retrievable and matches its digest" do
    TYPES.product(LOCALES).each do |type, locale|
      snapshot = Legal::Content.find(type: type, locale: locale, version: Legal::Versions.current).body_sha256
      assert_equal Legal::Versions.registered_digest(type: type, locale: locale, version: Legal::Versions.current), snapshot
    end
  end

  test "an unknown version is rejected" do
    assert_raises(ArgumentError) { Legal::Content.find(type: "terms", locale: "en", version: "9.9") }
  end
end
