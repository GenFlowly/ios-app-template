module TemplateLanes
  # The Sentry release of an upload: its name and the sentry-cli calls that make it.
  module Sentry
    module_function

    # The release the app reports, the same name as SentryAdapter's `SentrySettings.releaseName(of:)`:
    # bundle ID @ version + build.
    def release_name(identifier, version, build)
      "#{identifier}@#{version}+#{build}"
    end

    # sentry-cli reads the token, organization and project from SENTRY_AUTH_TOKEN, SENTRY_ORG and SENTRY_PROJECT,
    # so none of them lands in the log.
    def commands(release, dsym_dir)
      [
        ["sentry-cli", "releases", "new", release],
        ["sentry-cli", "releases", "set-commits", release, "--auto", "--ignore-missing"],
        ["sentry-cli", "debug-files", "upload", "--include-sources", dsym_dir],
        ["sentry-cli", "releases", "finalize", release]
      ]
    end
  end
end
