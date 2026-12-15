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
| `ObservabilityKit` | The `ErrorReporter` seam, the OSLog reporter, the app logger, timing spans | nothing |
| `SentryAdapter` | The Sentry reporter: errors, crashes, hangs, logs, traces, scrubbing | ObservabilityKit, sentry-cocoa |
| `ConfigKit` | Typed xcconfig values read through Info.plist, checked at launch | nothing |

`dependencies.json` holds the same table for `scripts/check_dependencies.py`, which fails on any import a module's row
doesn't allow.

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

## Working on the template

```sh
git config core.hooksPath .githooks                       # gitleaks on every commit
python3 scripts/check_dependencies.py                     # imports follow dependencies.json
python3 -m unittest discover -s scripts/tests -p 'test_*.py'
xcodebuild test -scheme IOSAppTemplate-Package -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Releases: semver tags, and a CHANGELOG entry with upgrade notes. Major: a public API break or a step every app must
take. Minor: something new. Patch: a fix.
