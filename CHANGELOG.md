# Changelog

Every release has the four sections below. **Upgrade notes** says what an app must do when it takes the release,
or "None". The weekly upgrade PR copies them into its description.

## Unreleased

### Added
- Nothing yet.

### Changed
- Nothing yet.

### Fixed
- A theme a unit test sets reaches the app's views. `StarterTests` linked `DesignKit`, which the app links too, and
  each ended up with its own copy, so `.theme(.app)` in a test drew the app's screens in the missing theme's magenta
  (`everyScreenRenders` only checks that an image comes back). `StarterTests` now links only `TestKit` and reaches
  the app's packages, `ConfigKit` included, through the app. The testing block in AGENTS.md says so.
- CI's upgrade test passes when the checkout's agent rules changed after the last release. The app it upgrades
  builds against the checkout, so `upgrade_template.py --source-as-package` now also gives it the checkout's
  AGENTS.md blocks, even when VERSION is unchanged and nothing else moves.

### Upgrade notes
- In Xcode, remove `DesignKit` and `ConfigKit` from the `<App>Tests` target's Frameworks and Libraries, leaving
  `TestKit`. Until then a theme your unit tests set doesn't reach the app's views.

## 1.0.1 (2026-12-15)

### Added
- None.

### Changed
- New apps pin ios-components 1.0.1.

### Fixed
- The Example app's audit walk failed on Xcode 27.2 in Japanese: the audit read the language list's
  "日本語（iPhoneの設定）" as "may be clipped at larger Dynamic Type sizes", though it wraps with nothing cut.
  ios-components 1.0.1's UITestKit sets that reading aside.

### Upgrade notes
- None. The weekly component library PR moves an app to ios-components 1.0.1.

## 1.0.0 (2026-12-15)

The first release.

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
- The shared release lanes (`fastlane/Fastfile`), which need fastlane 2.222.0 or later: `tests` (the tests, then the
  coverage gate, the translation check and the AGENTS.md check), `beta`, `release` and `ensure_app_record`. Versions
  come from App Store Connect with `MARKETING_VERSION` as the floor, each upload is tagged `app-v<version>+<build>`
  with "What to test" from the commits since the previous tag, and a Release build stops before it starts when a
  required value is a placeholder or a DSN has no Sentry credentials. The helpers are tested with minitest at 85%.
- The starter (`Starter/`) and `scripts/bootstrap.py`, which makes an app from it with the template and the
  component library pinned; `scripts/xcodeproj.py` writes its Xcode project, scheme and test plan. The starter's
  screens are built from the library's components: a list with an empty state and a detail screen, and Settings
  with the appearance, the in-app language (`LanguagePicker`) and About.
- `scripts/localization.py check`: the nine languages from the translations block, comments, translated values,
  placeholders, plural forms and never-translate terms.
- `scripts/agents_check.py`: the template's and the library's AGENTS.md blocks (project, observability, config,
  testing, translations, releases) are present and unedited, the app section is filled in, CLAUDE.md imports it.
- The reusable workflow `.github/workflows/ios.yml` (tests, coverage, then `beta` or `release`, one upload at a time
  per app), and `scripts/run_with_secrets.py`, which gives the upload step the app's inherited secrets.
- `SentryReporter.sendTestCrash()`, for a Settings row that production builds never show.
- `scripts/upgrade_template.py`, which moves an app to a newer template or component library release (pins,
  workflow refs, that owner's AGENTS.md blocks, the notes for the PR), and the weekly `upgrade.yml` workflow that
  opens those PRs. CI's upgrade test moves an app made at the last release to the PR.

### Changed
- None: the first release.

### Fixed
- None: the first release.

### Upgrade notes
- None: the first release.
