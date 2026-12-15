# Changelog

Every release has the four sections below. **Upgrade notes** says what an app must do when it takes the release,
or "None". The weekly upgrade PR copies them into its description.

## Unreleased

### Added
- The package with `ObservabilityKit`, `SentryAdapter` and `ConfigKit`, and the import check (`dependencies.json`).
- `ObservabilityKit`: `AppObservability.start(reporter:ignoring:)`, `capture`, `captureMessage`, `measure` and
  `startSpan`; the `ErrorReporter` and `TimingSpan` protocols; `OSLogReporter` (the default); `AppLog`.
- `SentryAdapter`: `AppObservability.start(sentry:)` with `SentrySettings` (DSN, stage, the app's API hosts, trace
  sample rate, minimum log level, release `bundleID@version+build`). Sends errors, crashes, app hangs (minus SDK 9's
  idle-run-loop false positive), traces, logs and sessions; keeps query strings out and `sendDefaultPii` off.
- `ConfigKit`: `ConfigKey<Value>` for String, URL, Bool, Int, their optionals and string enums; `ConfigReader`, which
  tells a missing value from a placeholder; `checkAtLaunch`, which stops a Debug build and logs a fault in Release.
- CI: `scripts/coverage_gate.py` gates each target in `coverage.json` at 85% of lines, `scripts/check_api.py`
  checks the public API against the last release tag (a break needs the `major` label), and the scripts' own tests
  run under `coverage` at 85%.
- The shared release lanes (`fastlane/Fastfile`): `tests`, `beta`, `release` and `ensure_app_record`. Versions
  come from App Store Connect with `MARKETING_VERSION` as the floor, each upload is tagged `app-v<version>+<build>`
  with "What to test" from the commits since the previous tag, and a Release build stops before it starts when a
  required value is a placeholder or a DSN has no Sentry credentials. The helpers are tested with minitest at 85%.

### Changed
- Nothing yet.

### Fixed
- Nothing yet.

### Upgrade notes
- None.
