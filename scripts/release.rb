#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "shellwords"
require "time"
require "tmpdir"

module Release
  ROOT = File.expand_path("..", __dir__)
  TEAM_ID = "RKZQ3886V8"
  SIGNING_IDENTITY = "Developer ID Application"
  NOTARY_PROFILE = "notarytool"
  BUNDLE_ID = "dev.oddly.anelli"
  APP_NAME = "Anelli"
  REPOSITORY = "acarr/anelli"
  SPARKLE_ACCOUNT = "anelli"
  MINIMUM_SYSTEM = "14.0"

  DMG_ART = File.join(ROOT, "scripts", "release", "dmg")
  DMG_ART_FILES = %w[settings.py layout.json background.png background@2x.png].freeze
  DMGBUILD = %w[uvx --python 3.13 --from dmgbuild==1.6.7 --with ds-store==1.3.3 --with mac-alias==2.2.3 dmgbuild].freeze
  SPARKLE_TOOLS = File.join(ROOT, "build", "SourcePackages", "artifacts", "sparkle", "Sparkle", "bin")

  USAGE = <<~TEXT
    Usage: ruby scripts/release.rb build|preflight|dmg-preview
           ruby scripts/release.rb --help (or -h)

    Builds Anelli to share, signed with Developer ID, outside the App Store.

      build        (make release) Archives the Release build, signs it with Developer ID, notarizes
                   and staples it, then makes:
                     - Anelli-<version>.dmg: the app and an Applications link on the release art,
                       signed, notarized and stapled, so it opens with no Gatekeeper warning;
                     - Anelli-<version>.zip: the app for Sparkle, signed with Sparkle's EdDSA key;
                     - appcast.xml: the update feed, pointing at the zip on the v<version> GitHub
                       release (the app reads it from releases/latest/download/appcast.xml).
      preflight    (make release-preflight) Checks the certificate, the notary login, dmgbuild and
                   Sparkle's key.
      dmg-preview  (make dmg) An ad hoc signed Release build in a DMG with the release look, to check
                   the art in Finder. Not for sharing.

    Needs, once per Mac (preflight checks them):
      - A "Developer ID Application" certificate for team #{TEAM_ID}
        (Xcode > Settings > Accounts > Manage Certificates).
      - The notary login, saved as the keychain profile "#{NOTARY_PROFILE}":
        xcrun notarytool store-credentials #{NOTARY_PROFILE} --apple-id <Apple ID> --team-id #{TEAM_ID}
      - Sparkle's private key in the login Keychain, under the account "#{SPARKLE_ACCOUNT}". Make it once
        with build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account #{SPARKLE_ACCOUNT}
        and put the public key it prints in project.yml (SPARKLE_PUBLIC_KEY, Release).
      - uv (brew install uv). The DMG window is made by a pinned dmgbuild, which uvx fetches on first use.
        The art is in scripts/release/dmg/ (make dmg-background draws it).

    Version: MARKETING_VERSION in project.yml. Build number: the commit count of HEAD. The working tree
    must be clean, so the build is exactly a commit.

    CI (.github/workflows/release.yml) imports the certificate, the notary login and Sparkle's key into
    a temporary keychain and names it in ANELLI_RELEASE_KEYCHAIN, which notarytool then reads.

    Output goes in build/release/Anelli-<version>-<build>/. Re-running resumes: a finished step is
    skipped, and a notarization already sent is waited for, not sent again.
  TEXT

  class Failure < StandardError; end

  module_function

  def step(text) = puts("\n▸ #{text}")
  def done(text) = puts("  ✓ #{text}")
  def skipped(text) = puts("  · #{text} (skipped)")
  def note(text) = puts("  #{text}")

  def marketing_version(project_yml)
    project_yml[/^\s*MARKETING_VERSION:\s*"?([0-9][0-9A-Za-z.\-]*)"?\s*$/, 1] or raise Failure, "No MARKETING_VERSION in project.yml"
  end

  def public_key(project_yml)
    project_yml[/^\s*SPARKLE_PUBLIC_KEY:\s*([A-Za-z0-9+\/=]{40,})\s*$/, 1] or raise Failure, "No Release SPARKLE_PUBLIC_KEY in project.yml"
  end

  def label(version, build) = "#{APP_NAME}-#{version}-#{build}"

  def download_url(version, file) = "https://github.com/#{REPOSITORY}/releases/download/v#{version}/#{file}"

  def signature_problems(name, details)
    found = []
    unless details.include?("Authority=Developer ID Application:") && details.include?("TeamIdentifier=#{TEAM_ID}")
      found << "#{name}: not signed with Developer ID (#{TEAM_ID})"
    end
    found << "#{name}: no secure timestamp" unless details.match?(/^Timestamp=/)
    found << "#{name}: hardened runtime is off" unless details.match?(/flags=0x\h+\([^)]*runtime/)
    found
  end

  def entitlement_problems(entitlements_xml)
    entitlements_xml.include?("get-task-allow") ? ["the app has get-task-allow (notarization refuses it)"] : []
  end

  def info_problems(info, version:, build:)
    expected = { "CFBundleIdentifier" => BUNDLE_ID, "CFBundleShortVersionString" => version, "CFBundleVersion" => build }
    found = expected.filter_map do |key, value|
      "Info.plist #{key} is #{info[key].inspect}, expected #{value.inspect}" unless info[key] == value
    end
    found << "Info.plist has no SUPublicEDKey, so updates would be refused" if info["SUPublicEDKey"].to_s.empty?
    found << "Info.plist has no SUFeedURL" if info["SUFeedURL"].to_s.empty?
    found
  end

  def dmg_content_problems(entries)
    ["#{APP_NAME}.app", "Applications", ".background.tiff", ".DS_Store", ".VolumeIcon.icns"]
      .reject { |name| entries.include?(name) }
      .map { |name| "the DMG has no #{name}" }
  end

  def sparkle_signature(output)
    signature = output[/sparkle:edSignature="([^"]+)"/, 1]
    length = output[/length="(\d+)"/, 1]
    raise Failure, "sign_update gave no signature:\n#{output}" unless signature && length

    { signature: signature, length: length }
  end

  def appcast(version:, build:, zip:, signature:, length:, published: Time.now.utc)
    <<~XML
      <?xml version="1.0" encoding="utf-8"?>
      <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
        <channel>
          <title>#{APP_NAME}</title>
          <link>https://github.com/#{REPOSITORY}/releases</link>
          <item>
            <title>#{APP_NAME} #{version}</title>
            <pubDate>#{published.rfc2822}</pubDate>
            <link>https://github.com/#{REPOSITORY}/releases/tag/v#{version}</link>
            <sparkle:version>#{build}</sparkle:version>
            <sparkle:shortVersionString>#{version}</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>#{MINIMUM_SYSTEM}</sparkle:minimumSystemVersion>
            <enclosure url="#{download_url(version, zip)}" length="#{length}" type="application/octet-stream" sparkle:edSignature="#{signature}"/>
          </item>
        </channel>
      </rss>
    XML
  end

  def notary_auth(environment = ENV)
    keychain = environment["ANELLI_RELEASE_KEYCHAIN"].to_s
    ["--keychain-profile", NOTARY_PROFILE, *(keychain.empty? ? [] : ["--keychain", keychain])]
  end

  def developer_id_hash(identities)
    identities.lines.find { |line| line.include?("\"#{SIGNING_IDENTITY}:") && line.include?("(#{TEAM_ID})\"") }&.[](/\b(\h{40})\b/, 1)
  end

  def dmgbuild_command(app, volume_name:, output:)
    [*DMGBUILD, "--settings", File.join(DMG_ART, "settings.py"), "-D", "app=#{app}", "-D", "art=#{DMG_ART}", volume_name, output]
  end

  module Shell
    module_function

    def run(*command, chdir: ROOT)
      output, status = Open3.capture2e(*command, chdir: chdir)
      raise Failure, "#{command.first(3).join(' ')} failed:\n#{output}" unless status.success?

      output
    end

    def capture(*command, chdir: ROOT)
      output, status = Open3.capture2e(*command, chdir: chdir)
      [output, status.exitstatus]
    end

    def succeeds?(*command) = capture(*command).last.zero?

    def stream(*command, chdir: ROOT)
      raise Failure, "#{command.first(2).join(' ')} failed" unless system(*command, chdir: chdir)
    end
  end

  def sparkle_tool(name)
    path = File.join(SPARKLE_TOOLS, name)
    return path if File.executable?(path)

    Shell.run("xcodegen", "generate", "--quiet")
    Shell.run("xcodebuild", "-resolvePackageDependencies", "-project", "Anelli.xcodeproj", "-clonedSourcePackagesDirPath",
              File.join(ROOT, "build", "SourcePackages"))
    raise Failure, "Sparkle's #{name} is missing from #{SPARKLE_TOOLS}" unless File.executable?(path)

    path
  end

  def preflight
    step("Preflight")
    identity = developer_id_hash(Shell.run("security", "find-identity", "-v", "-p", "codesigning"))
    raise Failure, "No Developer ID Application certificate for team #{TEAM_ID} in the keychain." unless identity

    done("Developer ID Application certificate for #{TEAM_ID}")
    _, status = Shell.capture("xcrun", "notarytool", "history", *notary_auth, "--output-format", "json")
    unless status.zero?
      raise Failure, "notarytool can't read the login \"#{NOTARY_PROFILE}\". If the Mac is locked, unlock it and run again: " \
                     "macOS hides the login while the Mac is locked. If it was never saved, run:\n" \
                     "  xcrun notarytool store-credentials #{NOTARY_PROFILE} --apple-id <Apple ID> --team-id #{TEAM_ID}"
    end
    done("notarytool profile \"#{NOTARY_PROFILE}\" works")
    check_sparkle_key
    check_dmgbuild
    identity
  end

  def check_sparkle_key
    expected = public_key(File.read(File.join(ROOT, "project.yml")))
    output, = Shell.capture(sparkle_tool("generate_keys"), "--account", SPARKLE_ACCOUNT, "-p")
    unless output.strip == expected
      raise Failure, "Sparkle's key for \"#{SPARKLE_ACCOUNT}\" in the Keychain does not match project.yml's SPARKLE_PUBLIC_KEY.\n#{output}"
    end
    done("Sparkle key \"#{SPARKLE_ACCOUNT}\" matches project.yml")
  end

  def check_dmgbuild
    missing = DMG_ART_FILES.reject { |name| File.exist?(File.join(DMG_ART, name)) }
    raise Failure, "scripts/release/dmg/ lacks #{missing.join(', ')}. Draw the background: make dmg-background" if missing.any?

    output, status = Shell.capture(*DMGBUILD, "--help")
    raise Failure, "The pinned dmgbuild does not run:\n#{output}" unless status.zero?

    done("dmgbuild 1.6.7 (through uvx) and the DMG art")
  rescue Errno::ENOENT
    raise Failure, "uv is not installed; dmgbuild, which lays out the DMG window, runs through it. Run: brew install uv"
  end

  def make_dmg(app, output:)
    FileUtils.rm_f(output)
    Shell.run(*dmgbuild_command(app, volume_name: APP_NAME, output: output))
    found = dmg_problems(output)
    raise Failure, "The DMG is not right:\n  #{found.join("\n  ")}" if found.any?
  end

  def dmg_problems(dmg)
    Dir.mktmpdir("anelli-dmg") do |tmp|
      mount = File.join(tmp, "volume")
      Shell.run("hdiutil", "attach", dmg, "-nobrowse", "-readonly", "-noverify", "-noautoopen", "-mountpoint", mount)
      begin
        found = dmg_content_problems(Dir.children(mount))
        link = File.join(mount, "Applications")
        found << "Applications is not a link to /Applications" if File.symlink?(link) && File.readlink(link) != "/Applications"
        app = File.join(mount, "#{APP_NAME}.app")
        if File.directory?(app)
          output, status = Shell.capture("codesign", "--verify", "--deep", "--strict", app)
          found << "the app in the DMG fails codesign --verify: #{output.strip}" unless status.zero?
        end
        found
      ensure
        Shell.capture("hdiutil", "detach", mount, "-force") unless Shell.succeeds?("hdiutil", "detach", mount)
      end
    end
  end

  def dmg_preview
    step("Preview DMG (ad hoc signed, not notarized)")
    check_dmgbuild
    dir = File.join(ROOT, "build", "release", "preview")
    Shell.run("xcodegen", "generate", "--quiet")
    note("Building Release, ad hoc signed…")
    Shell.stream("xcodebuild", "build", "-project", "Anelli.xcodeproj", "-scheme", "Anelli", "-configuration", "Release",
                 "-destination", "generic/platform=macOS", "-derivedDataPath", File.join(dir, "DerivedData"), "-quiet",
                 "CODE_SIGN_IDENTITY=-", "DEVELOPMENT_TEAM=", "OTHER_CODE_SIGN_FLAGS=")
    app = File.join(dir, "DerivedData", "Build", "Products", "Release", "#{APP_NAME}.app")
    output = File.join(dir, "#{APP_NAME}-preview.dmg")
    make_dmg(app, output: output)
    done(output.delete_prefix("#{ROOT}/"))
    note("See it: open #{output.shellescape}")
  end

  class Build
    attr_reader :version, :number, :dir

    def initialize
      @version = Release.marketing_version(File.read(File.join(ROOT, "project.yml")))
      @number = Shell.run("git", "rev-list", "--count", "HEAD").strip
      @dir = File.join(ROOT, "build", "release", Release.label(version, number))
    end

    def archive_path = File.join(dir, "#{APP_NAME}.xcarchive")
    def app = File.join(dir, "export", "#{APP_NAME}.app")
    def dmg = File.join(dir, "#{APP_NAME}-#{version}.dmg")
    def zip = File.join(dir, "#{APP_NAME}-#{version}.zip")
    def feed = File.join(dir, "appcast.xml")

    def run
      @identity = Release.preflight
      require_clean_tree
      Release.step("#{APP_NAME} #{version} (#{number}), #{Shell.run('git', 'rev-parse', '--short', 'HEAD').strip}")
      claim_dir
      build_signed_app
      notarize_app
      package_update
      package_dmg
      Release.step("Done: #{dir.delete_prefix("#{ROOT}/")}/")
      [dmg, zip, feed].each { |path| Release.note(File.basename(path)) }
    end

    def claim_dir
      head = Shell.run("git", "rev-parse", "HEAD").strip
      record = File.join(dir, "commit")
      if File.directory?(dir) && !(File.file?(record) && File.read(record).strip == head)
        Release.note("#{dir.delete_prefix("#{ROOT}/")} held another commit's build: emptied")
        FileUtils.rm_rf(dir)
      end
      FileUtils.mkdir_p(dir)
      File.write(record, "#{head}\n")
    end

    def require_clean_tree
      changes = Shell.run("git", "status", "--porcelain").strip
      return if changes.empty?

      raise Failure, "The working tree has changes or new files. Commit them (or remove them) first, so the build is " \
                     "exactly a commit:\n#{changes}"
    end

    def build_signed_app
      Release.step("Archive and export with Developer ID")
      return Release.skipped("signed app already built") if File.directory?(app) && problems.empty?

      FileUtils.rm_rf([archive_path, File.dirname(app)])
      Shell.run("xcodegen", "generate", "--quiet")
      Release.note("Archiving Release (a few minutes)…")
      Shell.stream("xcodebuild", "archive", "-project", "Anelli.xcodeproj", "-scheme", "Anelli",
                   "-configuration", "Release", "-destination", "generic/platform=macOS",
                   "-archivePath", archive_path, "-derivedDataPath", File.join(ROOT, "build", "release", "DerivedData"),
                   "-quiet", "CURRENT_PROJECT_VERSION=#{number}")
      Release.note("Exporting…")
      Shell.stream("xcodebuild", "-exportArchive", "-archivePath", archive_path, "-exportPath", File.dirname(app),
                   "-exportOptionsPlist", export_options, "-quiet")
      found = problems
      raise Failure, "The exported app is not signed right:\n  #{found.join("\n  ")}" if found.any?

      Release.done("archived and signed with Developer ID")
    end

    def notarize_app
      Release.step("Notarize the app")
      return Release.skipped("app already notarized and stapled") if stapled?(app)

      upload = File.join(dir, "notarize-app.zip")
      Shell.run("ditto", "-c", "-k", "--keepParent", app, upload)
      submit_and_wait(upload, record: File.join(dir, "notary-app.json"))
      Shell.run("xcrun", "stapler", "staple", app)
      raise Failure, "stapler validate failed on the app" unless stapled?(app)
      raise Failure, "Gatekeeper rejects the app:\n#{gatekeeper(app, :execute)}" unless gatekeeper(app, :execute).include?("source=Notarized Developer ID")

      FileUtils.rm_f(upload)
      Release.done("app notarized and stapled")
    end

    def package_update
      Release.step("Sparkle update")
      if File.exist?(zip) && File.exist?(feed)
        Release.skipped("#{File.basename(zip)} and appcast.xml exist")
      else
        FileUtils.rm_f(zip)
        Shell.run("ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", app, zip)
        signed = Release.sparkle_signature(Shell.run(Release.sparkle_tool("sign_update"), "--account", SPARKLE_ACCOUNT, zip))
        File.write(feed, Release.appcast(version: version, build: number, zip: File.basename(zip), **signed))
        Release.done("#{File.basename(zip)} signed with Sparkle's key; appcast.xml written")
      end
      verify_update
    end

    def verify_update
      signature = File.read(feed)[/sparkle:edSignature="([^"]+)"/, 1]
      _, status = Shell.capture(Release.sparkle_tool("sign_update"), "--account", SPARKLE_ACCOUNT, "--verify", zip, signature.to_s)
      raise Failure, "Sparkle's signature in appcast.xml does not verify against #{File.basename(zip)}" unless status.zero?

      Release.done("appcast.xml's signature verifies")
    end

    def package_dmg
      Release.step("DMG")
      return Release.skipped("#{File.basename(dmg)} exists, notarized") if File.exist?(dmg) && stapled?(dmg)

      record = File.join(dir, "notary-dmg.json")
      if File.exist?(record) && signed?(dmg)
        Release.skipped("#{File.basename(dmg)} already made, signed and sent")
      else
        FileUtils.rm_f(record)
        Release.note("Making the DMG: background, icon places, volume icon (dmgbuild)…")
        Release.make_dmg(app, output: dmg)
        Shell.run("codesign", "--force", "--sign", @identity, "--timestamp", dmg)
      end
      submit_and_wait(dmg, record: record)
      Shell.run("xcrun", "stapler", "staple", dmg)
      raise Failure, "stapler validate failed on the DMG" unless stapled?(dmg)
      raise Failure, "Gatekeeper rejects the DMG:\n#{gatekeeper(dmg, :open)}" unless gatekeeper(dmg, :open).include?("source=Notarized Developer ID")

      Release.done("#{File.basename(dmg)} signed, notarized and stapled")
    end

    def problems
      found = []
      output, status = Shell.capture("codesign", "--verify", "--deep", "--strict", app)
      found << "codesign --verify failed: #{output.strip}" unless status.zero?
      mach_o_files(app).each do |file|
        found += Release.signature_problems(file.delete_prefix("#{app}/"), Shell.capture("codesign", "-dvv", file).first)
      end
      found += Release.entitlement_problems(Shell.capture("codesign", "-d", "--entitlements", "-", "--xml", app).first)
      found + Release.info_problems(info, version: version, build: number)
    end

    private

    def info
      path = File.join(app, "Contents", "Info.plist")
      JSON.parse(Shell.run("plutil", "-convert", "json", "-o", "-", path))
    end

    def export_options
      path = File.join(dir, "ExportOptions.plist")
      File.write(path, <<~PLIST)
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
          <key>method</key><string>developer-id</string>
          <key>destination</key><string>export</string>
          <key>teamID</key><string>#{TEAM_ID}</string>
          <key>signingStyle</key><string>manual</string>
          <key>signingCertificate</key><string>#{SIGNING_IDENTITY}</string>
        </dict></plist>
      PLIST
      path
    end

    def submit_and_wait(path, record:)
      id = File.exist?(record) ? JSON.parse(File.read(record)).fetch("id") : submit(path, record)
      Release.note("Waiting for notarization #{id} (usually a few minutes)…")
      Shell.capture("xcrun", "notarytool", "wait", id, *Release.notary_auth)
      status = JSON.parse(Shell.run("xcrun", "notarytool", "info", id, *Release.notary_auth,
                                    "--output-format", "json")).fetch("status")
      return if status == "Accepted"

      log = Shell.capture("xcrun", "notarytool", "log", id, *Release.notary_auth).first
      FileUtils.rm_f(record)
      raise Failure, "Notarization #{id} ended #{status}. Apple's log:\n#{log}"
    end

    def submit(path, record)
      output = Shell.run("xcrun", "notarytool", "submit", path, *Release.notary_auth, "--output-format", "json")
      id = JSON.parse(output).fetch("id")
      File.write(record, JSON.pretty_generate({ "id" => id, "file" => File.basename(path), "submitted" => Time.now.utc.iso8601 }))
      id
    end

    def stapled?(path) = File.exist?(path) && Shell.succeeds?("xcrun", "stapler", "validate", path)
    def signed?(path) = File.exist?(path) && Shell.succeeds?("codesign", "--verify", path)

    def gatekeeper(path, type)
      command = ["spctl", "--assess", "--verbose=4", "--type", type.to_s]
      command += ["--context", "context:primary-signature"] if type == :open
      Shell.capture(*command, path).first
    end

    def mach_o_files(root)
      Dir.glob(File.join(root, "**", "*"), File::FNM_DOTMATCH)
         .select { |path| File.file?(path) && !File.symlink?(path) }
         .select { |path| Shell.capture("file", "-b", path).first.start_with?("Mach-O") }
    end
  end

  def main(arguments)
    case arguments
    in ["build"] then Build.new.run
    in ["preflight"] then preflight
    in ["dmg-preview"] then dmg_preview
    in ["--help"] | ["-h"] then puts USAGE
    else
      warn USAGE
      exit 2
    end
  rescue Failure => error
    warn "\n✗ #{error.message}"
    exit 1
  end
end

Release.main(ARGV) if $PROGRAM_NAME == __FILE__
