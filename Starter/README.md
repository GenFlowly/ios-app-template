# Starter

Made from the [iOS app template](https://github.com/GenFlowly/ios-app-template). The template's shared lanes,
workflows and Swift package are pinned in `.template-version`; the component library is pinned in the Xcode project.

## First steps

1. App Store Connect: create the app (Apps > + > New App, iOS, this app's bundle ID). Apple's API can't.
2. Add the app icon to `Starter/Assets.xcassets/AppIcon.appiconset` (1024 × 1024).
3. Replace the placeholder palette in `Starter/Assets.xcassets/Palette`, and map it in `Starter/Theme/AppTheme.swift`.
4. Fill in the app section of `AGENTS.md`: purpose, audience, voice, formality per language, glossary.
5. Sentry: create a project for the app, then set its four repo secrets (below).
6. Set the repo secret `UPGRADE_TOKEN` (below), so the weekly upgrade PRs can run CI.
7. Push to `development`: the build goes to TestFlight.

## Where each value lives

| Value | Where |
| -- | -- |
| `APP_STORE_CONNECT_API_KEY_ID`, `_ISSUER_ID`, `_P8` | GenFlowly organisation secrets, shared with this repo |
| `IOS_DISTRIBUTION_CERT_P12`, `_PASSWORD`, `_ID` | GenFlowly organisation secrets, shared with this repo |
| `IOS_SENTRY_DSN`, `SENTRY_ORG`, `SENTRY_PROJECT`, `SENTRY_AUTH_TOKEN` | This repo's secrets |
| `UPGRADE_TOKEN`: a GitHub App or fine-grained token with contents, pull requests and workflows write access | This repo's secrets |
| The stage, API URLs and other public values | `BuildSettings/Environments/<stage>.xcconfig` |
| The bundle ID, team and project names | `fastlane/Fastfile` (`APP_SETTINGS`) |

CI writes `BuildSettings/CI.xcconfig` from the secrets for each build; it is never committed.

## Layout

- `Starter/App`: the composition root (`AppEnvironment`), launch options and the root view.
- `Starter/Features/<Feature>`: a screen, its view model and nothing else; tests in `StarterTests`.
- `Starter/Theme/AppTheme.swift`: this app's colours, fonts, spacing and radii, read by every component.
- `BuildSettings`: an xcconfig per stage (local, development, production). Secrets come from CI.
- `Starter/Localizable.xcstrings`: every string, with a comment, in the nine languages.

## Tests and releases

```sh
fastlane ios tests          # unit and UI tests, coverage, then the translation and AGENTS.md checks
```

`.github/workflows` calls the template's workflows: CI on every PR, TestFlight on `development`, the App Store
draft on `main`, and a weekly PR for each new template or component library release.

The UI tests walk every screen with Apple's accessibility audit in light, dark, the largest text size, every
language and the bounded-string pseudolanguage. Coverage must stay at 85% or more.
