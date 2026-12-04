# frozen_string_literal: true

require "minitest/autorun"
require "rexml/document"
require_relative "../release"

class ReleaseTest < Minitest::Test
  PROJECT = <<~YAML
    settings:
      base:
        MARKETING_VERSION: "0.1.0"
    targets:
      Anelli:
        settings:
          base:
            SPARKLE_PUBLIC_KEY: ""
          configs:
            Release:
              SPARKLE_PUBLIC_KEY: AAAAbsyIsyPlQLjdjfELo9ep2ZinIlYPzpU1CbqLj0=
  YAML

  SIGNED = <<~TEXT
    Executable=/tmp/Anelli.app/Contents/MacOS/Anelli
    CodeDirectory v=20500 size=1 flags=0x10000(runtime) hashes=1+7 location=embedded
    Authority=Developer ID Application: Alex Carr (RKZQ3886V8)
    Timestamp=Dec 4, 2026 at 10:00:00 AM
    TeamIdentifier=RKZQ3886V8
  TEXT

  def test_reads_the_version_and_the_release_key_not_the_empty_debug_one
    assert_equal "0.1.0", Release.marketing_version(PROJECT)
    assert_equal "AAAAbsyIsyPlQLjdjfELo9ep2ZinIlYPzpU1CbqLj0=", Release.public_key(PROJECT)
    assert_raises(Release::Failure) { Release.public_key("SPARKLE_PUBLIC_KEY: \"\"\n") }
  end

  def test_a_developer_id_signature_with_runtime_and_timestamp_passes
    assert_empty Release.signature_problems("Anelli", SIGNED)
  end

  def test_an_ad_hoc_signature_fails_three_ways
    found = Release.signature_problems("Anelli", "Signature=adhoc\nCodeDirectory flags=0x2(adhoc)\n")
    assert_equal 3, found.size
  end

  def test_get_task_allow_is_refused
    assert_equal 1, Release.entitlement_problems("<key>com.apple.security.get-task-allow</key><true/>").size
    assert_empty Release.entitlement_problems("<dict/>")
  end

  def test_info_plist_needs_the_right_ids_and_sparkle_keys
    info = { "CFBundleIdentifier" => "dev.oddly.anelli", "CFBundleShortVersionString" => "0.1.0", "CFBundleVersion" => "12",
             "SUPublicEDKey" => "key", "SUFeedURL" => "https://example.com/appcast.xml" }
    assert_empty Release.info_problems(info, version: "0.1.0", build: "12")
    found = Release.info_problems(info.merge("CFBundleIdentifier" => "dev.oddly.anelli.dev", "SUPublicEDKey" => ""), version: "0.1.0", build: "12")
    assert_equal 2, found.size
  end

  def test_the_dmg_needs_the_app_the_link_and_the_art
    complete = ["Anelli.app", "Applications", ".background.tiff", ".DS_Store", ".VolumeIcon.icns"]
    assert_empty Release.dmg_content_problems(complete)
    assert_equal ["the DMG has no Applications"], Release.dmg_content_problems(complete - ["Applications"])
  end

  def test_reads_sparkles_signature
    signed = Release.sparkle_signature(%(sparkle:edSignature="c2lnbmF0dXJl==" length="4096"\n))
    assert_equal({ signature: "c2lnbmF0dXJl==", length: "4096" }, signed)
    assert_raises(Release::Failure) { Release.sparkle_signature("Error: no key\n") }
  end

  def test_the_appcast_points_at_the_tagged_release
    xml = Release.appcast(version: "0.1.0", build: "12", zip: "Anelli-0.1.0.zip", signature: "c2ln", length: "4096",
                          published: Time.utc(2026, 12, 4, 10))
    document = REXML::Document.new(xml)
    item = document.elements["rss/channel/item"]
    enclosure = item.elements["enclosure"]
    assert_equal "https://github.com/acarr/anelli/releases/download/v0.1.0/Anelli-0.1.0.zip", enclosure.attributes["url"]
    assert_equal "c2ln", enclosure.attributes["sparkle:edSignature"]
    assert_equal "4096", enclosure.attributes["length"]
    assert_equal "12", item.elements["sparkle:version"].text
    assert_equal "0.1.0", item.elements["sparkle:shortVersionString"].text
    assert_equal "14.0", item.elements["sparkle:minimumSystemVersion"].text
  end

  def test_finds_the_teams_developer_id_certificate
    identities = <<~TEXT
      1) 1111111111111111111111111111111111111111 "Apple Development: Alex Carr (AAAAAAAAAA)"
      2) 2222222222222222222222222222222222222222 "Developer ID Application: Alex Carr (RKZQ3886V8)"
    TEXT
    assert_equal "2222222222222222222222222222222222222222", Release.developer_id_hash(identities)
    assert_nil Release.developer_id_hash(identities.lines.first)
  end

  def test_notarytool_reads_the_ci_keychain_only_when_one_is_named
    assert_equal ["--keychain-profile", "notarytool"], Release.notary_auth({})
    assert_equal ["--keychain-profile", "notarytool"], Release.notary_auth({ "ANELLI_RELEASE_KEYCHAIN" => "" })
    assert_equal ["--keychain-profile", "notarytool", "--keychain", "/tmp/release.keychain-db"],
                 Release.notary_auth({ "ANELLI_RELEASE_KEYCHAIN" => "/tmp/release.keychain-db" })
  end
end
