# iOS app template

How every new GenFlowly iOS app is made and shipped. UI comes from the separate
[component library](https://github.com/GenFlowly/ios-components).

## Two kinds of content

| | What | How an app gets it | Who changes it after |
| -- | -- | -- | -- |
| **Starter** (`Starter/`) | The app skeleton, plists, entitlements, privacy manifest, xcconfig stages, a String Catalog in the nine languages, the app's palette and `AppTheme.swift`, `AGENTS.md`, test targets and starter tests | Copied once by `scripts/bootstrap.py` | The app |
| **Shared** | This Swift package, the fastlane lanes (`fastlane/`), the GitHub workflows (`.github/workflows/`) and the scripts (`scripts/`) | By version: one pin per app, `.template-version` | Only the template |

The package, lanes, workflows and scripts are released together under one tag, such as `v1.4.0`. An app pins that
version in `.template-version`, and a weekly workflow in the app opens a PR when a new release is out. The component
library has its own version, pinned in the app's Xcode project and upgraded by its own PR.

## The package

| Module | Holds | Depends on |
| -- | -- | -- |
| `ObservabilityKit` | `AppObservability` (installed once at launch), the `ErrorReporter` seam, the OSLog reporter, `AppLog`, timing spans | nothing |
| `SentryAdapter` | The Sentry reporter: errors, crashes, hangs, logs, traces, sessions, query-string scrubbing | ObservabilityKit, sentry-cocoa |
| `ConfigKit` | Typed config keys read through Info.plist, placeholder detection, the launch check | nothing |

`dependencies.json` holds the same table for `scripts/check_dependencies.py`, which fails on any import a module's row
doesn't allow.

At launch an app checks its config, then starts observability. With no DSN there's no Sentry, and everything goes to
OSLog.

```swift
enum Config {
    static let stage = ConfigKey<String>("APP_STAGE")
    static let apiBaseURL = ConfigKey<URL>("API_BASE_URL")
    static let sentryDSN = ConfigKey<String?>("SENTRY_DSN")
}

let config = ConfigReader()
config.checkAtLaunch([Config.stage, Config.apiBaseURL, Config.sentryDSN])   // Debug: stops, naming every bad key
AppObservability.start(sentry: SentrySettings(
    dsn: try? config.value(Config.sentryDSN),
    environment: (try? config.value(Config.stage)) ?? "",
    apiHosts: [try? config.value(Config.apiBaseURL)].compactMap { $0 }
))

let log = AppLog(category: "sync")
log.info("Synced the inbox", attributes: ["count": "12"])            // OSLog, and Sentry logs when it's on
AppObservability.capture(error, context: ["screen": "inbox"])
let inbox = try await AppObservability.measure("inbox", operation: "load") { span in try await api.inbox() }
```

The release name is `bundleID@version+build` (`SentrySettings.releaseName(of:)`); the release lane uploads the dSYMs
to the same name.

## Rules

1. Logic lives in plain types with no UI, and views stay thin, so 85% coverage means something.
2. Every third-party SDK sits behind a protocol, in a module of its own. Replacing it touches one module.
3. Every value comes from xcconfig stages or CI secrets, and every colour, font and size from the app's theme.
   Nothing is hardcoded in the template or the library.
4. Every PR's public API is checked against the last release. A break needs a major version and upgrade notes.
5. CI generates the Example app from the starter on every PR, and upgrades an Example app made at the last release.
6. Shared code changes only in the template or the library, never in an app's copy.
7. Swift 6 language mode with strict concurrency. iOS 18 is the minimum.
8. Each feature can be off. With no DSN, there's no Sentry.
9. Code dependencies go one way: apps use this package and the component library, and neither depends on the
   other's code.

## Coverage

Each module, the scripts, the lane helpers and the Example app must each reach 85%. Only test code and `#Preview`
blocks are excluded; anything else needs a line here saying why.

`coverage.json` names the targets `scripts/coverage_gate.py` gates and the threshold. The gate reads
`xcrun xccov view --report --json`, fails a target under the threshold or missing from the report, and lists the
least-covered files of a failing target in the job summary. A target with no executable lines is n/a. Test targets
are never gated, and the `#Preview` macro's expansions come off their file. With Xcode 27.2 the compiler gives macro
expansions no coverage at all, so a `#Preview` block already costs nothing there.

## The release lanes

`fastlane/Fastfile` holds the lanes every app uses: `tests`, `beta`, `release` and `ensure_app_record`. An app's own
Fastfile only sets `APP_SETTINGS` (bundle ID, name, team, project, scheme, test targets and the values its Release
build must have) and imports the shared one at its pinned version:

```ruby
import_from_git(url: "https://github.com/GenFlowly/ios-app-template", path: "fastlane/Fastfile",
                version: File.read("../.template-version").strip.delete_prefix("v"))
```

The settings, secrets and lanes are described at the top of `fastlane/Fastfile`. Each upload takes the next patch
version above what App Store Connect has seen (with `MARKETING_VERSION` as the floor) and the next build number,
tags its commit `app-v<version>+<build>`, and lists the commit subjects since the previous tag as TestFlight's
"What to test". `import_from_git` checks out only the Fastfile and `fastlane/actions/` at the pinned tag, so the lane
helpers live in `fastlane/actions/lib/`.

## Working on the template

```sh
git config core.hooksPath .githooks                       # gitleaks on every commit
python3 scripts/check_dependencies.py                     # imports follow dependencies.json
python3 -m unittest discover -s scripts/tests -p 'test_*.py'
xcodebuild test -scheme IOSAppTemplate-Package -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -enableCodeCoverage YES -resultBundlePath build/package.xcresult
python3 scripts/coverage_gate.py build/package.xcresult --config coverage.json
python3 scripts/check_api.py                              # public API against the last release tag
ruby fastlane/test/run.rb                                 # lane helper tests, 85% of lines (stdlib Coverage)
```

CI runs these on every PR, plus the scripts' own coverage (85%) and gitleaks. The API check fails on a break unless
the PR has the `major` label; before the first release there is no tag and it passes with a notice.

Releases: semver tags, and a CHANGELOG entry with upgrade notes. Major: a public API break or a step every app must
take. Minor: something new. Patch: a fix.
