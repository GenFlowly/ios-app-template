# Working on the iOS app template

This repo is how new GenFlowly iOS apps are made and shipped. Apps copy `Starter/` once and use everything else
by version, so a change here reaches every app through an upgrade PR. Read README.md first.

## Rules

- Logic goes in plain types with no UI, with unit tests. Views stay thin.
- A third-party SDK sits behind a protocol, in a module of its own. Only `SentryAdapter` imports Sentry.
- A module imports only what its row in `dependencies.json` allows. Run `python3 scripts/check_dependencies.py`.
- No UI in this repo. Views, components, colours, fonts and gestures belong in the component library
  (GenFlowly/ios-components).
- Never hardcode a URL, ID, key, colour or size. Values come from xcconfig stages and CI secrets.
- Swift 6 language mode, strict concurrency, iOS 18 minimum.
- Every module, the scripts and the Example app stay at 85% line coverage or more. Never lower the threshold or add
  an exclusion; add tests.
- A change to a public API is a major version. A change every app must act on gets upgrade notes in CHANGELOG.md.
- Python scripts use the standard library and unittest only, so CI needs nothing installed but `coverage`.
- Never commit secrets. The pre-commit hook runs gitleaks: `git config core.hooksPath .githooks`.

## Before finishing

```sh
python3 scripts/check_dependencies.py
python3 -m unittest discover -s scripts/tests -p 'test_*.py'
xcodebuild test -scheme IOSAppTemplate-Package -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```
