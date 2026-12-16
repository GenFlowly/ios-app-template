# Starter

<!-- The app's own section is "This app": replace its prompts. Every block between template: or ios-components:
markers belongs to the template or the component library, and their upgrades rewrite it. -->

## This app

- **Purpose:** <what the app is for, in one or two sentences>
- **Audience:** <who uses it, and when>
- **Voice:** <how it talks, such as plain, warm and short; second person>
- **Formality per language:** <French "vous" or "tu", Spanish "tú" or "usted", Japanese polite form, and so on>
- **Glossary:** <the app's own words, with agreed translations>
- Never translate: Starter

<!-- template:project:start -->
## Project (from the iOS app template; a template upgrade rewrites this block)

- One composition root: `App/AppEnvironment.swift` builds every service, and views get what they need from it
  through the SwiftUI environment. No other singletons.
- A feature is a folder, `Features/<Feature>`, holding its screens and view model. Logic goes in the view model and
  plain types, never in views; views stay thin.
- Swift 6 language mode, strict concurrency, iOS 18 minimum.
- Build and test with `fastlane ios tests`: the unit and UI tests, the 85% coverage gate, then the translation and
  AGENTS.md checks, as CI runs them. Run it before finishing a change. It uses the iPhone 18 Pro simulator; name
  another with `device:"iPhone 17 Pro"`.
- The template's shared code (its Swift package, fastlane lanes and workflows) comes by version, pinned in
  `.template-version`; the component library is pinned in the Xcode project. Never copy or edit them here: an app
  that needs something different asks the template or the library for a setting.
<!-- template:project:end -->

<!-- template:observability:start -->
## Observability (from the iOS app template; a template upgrade rewrites this block)

- Report a handled error with `AppObservability.capture(error, context: [...])`, never by printing it. Cancellation
  is ignored for you.
- Log with `AppLog(category: "<feature>")` and its levels, never `print` or `NSLog`. Lines at `.info` and above also
  go to Sentry's logs.
- Time work that matters to the person with `AppObservability.measure("<name>", operation: "<kind>") { ... }`.
- Never put personal data in a log line, a tag or a span: no names, emails, content, tokens or query strings.
- Sentry starts only when the stage has `SENTRY_DSN`; without it everything goes to OSLog. Never import Sentry
  outside `SentryAdapter`.
<!-- template:observability:end -->

<!-- template:config:start -->
## Config (from the iOS app template; a template upgrade rewrites this block)

- URLs, IDs and keys come from the xcconfig stages (`BuildSettings/Environments/local`, `development`,
  `production`) through Info.plist and ConfigKit. Never hardcode one in Swift.
- A new value goes in every stage's xcconfig, in `BuildSettings/Info.plist` as `$(NAME)`, and as a `ConfigKey` in
  `App/AppConfig.swift`, added to `AppConfig.all` so the launch check covers it.
- In an xcconfig, write `//` as `/$()/`, or the rest of the line is a comment.
- Secrets (the Sentry DSN, API keys) stay empty in the committed stages; CI writes them into
  `BuildSettings/CI.xcconfig`, which is never committed. A value the release needs goes on the lanes' required list.
<!-- template:config:end -->

<!-- template:testing:start -->
## Testing (from the iOS app template; a template upgrade rewrites this block)

- The app target stays at 85% line coverage or more; `fastlane ios tests` and CI fail below it. Never lower the
  threshold or add an exclusion: add tests.
- Logic gets unit tests (Swift Testing) in `<App>Tests`. Test view models and plain types, not view internals.
- `<App>Tests` links only `TestKit`: it runs inside the app and reaches the app's packages through it. Linking
  one of them again gives the tests their own copy of `DesignKit`, and a theme a test sets misses the app's views.
- Every new screen joins the UI walk in `<App>UITests` (`AuditedUITestCase` from UITestKit). The walk audits it with
  Apple's accessibility audit in light, dark, the largest text size, each of the nine languages, and the
  bounded-string pseudolanguage. Fix what it finds; never set a finding aside without a comment saying why.
- Give controls accessibility identifiers. The person's own content uses identifiers starting with `user.`, on each
  `Text` that shows it: one on the row around it doesn't reach the text.
- Tests get their data from launch options and local fixtures, never from the network.
- The unit tests include the theme check (`ThemeChecks.problems(for: .app)` must be empty).
<!-- template:testing:end -->

<!-- template:translations:start -->
## Translations (from the iOS app template; a template upgrade rewrites this block)

Whoever writes a string translates it, in the same change. You are writing the code, so you know where the string
appears and what it does: translate it now. Nothing translates later, and CI never translates; it only checks.

| Language | Code |
| -- | -- |
| English (the source) | en |
| Chinese, Simplified (Mandarin) | zh-Hans |
| Hindi | hi |
| Spanish | es |
| Bengali | bn |
| French | fr |
| Arabic | ar |
| Portuguese (Brazil) | pt-BR |
| Japanese | ja |

Only these nine. Never add another language, and never use a translation service, script or CI job.

1. Every user-facing string goes through the String Catalog: `Text("…", comment: "…")` in a view, and
   `LocalizedStringResource("…", comment: "…").string(in: locale)` (`locale` from `@Environment(\.locale)`) for text
   a component takes as a `String` and for `.navigationTitle`, so it follows the in-app language. Never hardcoded
   text. The person's own content (names, notes) is shown with `Text(verbatim:)` and an accessibility identifier
   that starts with `user.`.
2. Every string has a comment, written as a literal: `[screen] Element. What it does. What each placeholder is.
   Any length limit.`, such as `[settings.about] Row label: the app's version number.`
3. In the same change, give every language in the table a translation, marked translated. Changing the English
   means changing every language too.
4. Translate from the context you have: the screen, the code, and the app's voice, formality and glossary (the app
   section of this file).
5. Keep every placeholder, with its type. When a language needs another order, use positional placeholders (`%1$@`).
6. Give each language every plural form it has: Arabic zero, one, two, few, many and other; Spanish, French and
   Portuguese one, many and other; English, Hindi and Bengali one and other; Chinese and Japanese other.
7. Where space is tight (buttons, tab titles), stay within the comment's limit with a shorter natural phrase, not an
   abbreviation.
8. Numbers, dates, times and currencies come from formatters, never from text in the string.
9. Before finishing, run `python3 <template>/scripts/localization.py check` and the UI tests' language walks.
<!-- template:translations:end -->

<!-- template:releases:start -->
## Releases (from the iOS app template; a template upgrade rewrites this block)

- Never set a build number or a version by hand. Raise `MARKETING_VERSION` in the Xcode project only to start a new
  minor or major version; the lanes take the next patch and build number from App Store Connect.
- A push to `development` uploads to TestFlight for internal testers. A push to `main` uploads to TestFlight and
  prepares the App Store version draft. A person submits for review in App Store Connect.
- Never commit secrets or signing files. CI writes `BuildSettings/CI.xcconfig` from the repository's secrets.
<!-- template:releases:end -->

<!-- ios-components:theme:start -->
## Theme (from the component library; a library upgrade rewrites this block)

The component library holds no colours, fonts or sizes. This app defines them, and components read them.

- Never write a colour, hex value, font size, spacing or corner radius number in a view. Use the theme's roles:
  `theme.colors.primary`, `.themeFont(.body)`, `theme.spacing.m`, `theme.radii.l`, with
  `@Environment(\.theme) private var theme`.
- The palette lives in this app's asset catalog: one colour set per colour, any name, each with an Any (light) and a
  Dark appearance. `AppTheme.swift` maps the palette to the library's roles: `primary`, `onPrimary`, `secondary`,
  `onSecondary`, `background`, `surface`, `surfaceVariant`, `textPrimary`, `textSecondary`, `border`, `focus`,
  `success`, `warning`, `danger`, `onDanger`. Fonts, spacing and radii are set there too.
- To change how the app looks, change the palette or the mapping in `AppTheme.swift`. Never the library.
- A new colour is a new colour set with light and dark values. Map it to a role, or use it as an app-only colour
  and add its pairings to the app's contrast list (`ThemeChecks.AppPair`).
- Every colour has light and dark values, unless the app locks its appearance in Info.plist.
- After any colour change, run the unit tests: the theme check (`ThemeChecks.problems(for:)`) must be empty. When a
  pair falls below WCAG AA (4.5:1 for text, 3:1 for graphics), fix the colour, never the check.
- Text styles follow Dynamic Type. A custom font is `.custom(name, size:, relativeTo:)` so it still scales. Never
  caption 2: Apple's audit reports it as only partly following Dynamic Type, and the theme check refuses it.
- Need a role the library doesn't have? Use an app-only colour. When a second app needs the same role, propose it
  for the library.
<!-- ios-components:theme:end -->

<!-- ios-components:components:start -->
## Components (from the component library; a library upgrade rewrites this block)

Look here before writing a view, and use a library component when one fits. When an app needs a component another app
also has, propose it for the library instead of copying it. The app's own views follow the library's rules: a label on
every control, tap targets of 44 × 44 points or more, text that grows with Dynamic Type, Reduce Motion respected, and
another way to do anything a gesture does.

Components take their text already localized, as a `String`, and so should `.navigationTitle`. Pass
`LocalizedStringResource("…", comment: "…").string(in: locale)`, with `locale` from `@Environment(\.locale)`, so the
text follows the in-app language choice at once, on screens under the one showing too. `String(localized:)` stays in
the language the app launched in, and a `Text` title isn't redrawn on a screen that's covered.

This list is generated from the components' doc comments (`scripts/components_block.py`).

### ComponentKit

- `ActionButton`: A button with a visible title: the main action on a screen, a secondary one beside it, or a destructive one.
- `DeletePhase`: Where a delete that was asked about stands.
- `DeleteConfirmation`: Asks before a delete that can't be undone: a title, what will be lost, why the last attempt failed if it did, then Cancel and Delete.
- `.deleteConfirmation(…)`: Presents a `DeleteConfirmation` in a sheet sized to it.
- `FlowLayout`: Lays views out along a line and wraps to a new line when the next one doesn't fit, like words in a sentence: chips, tags, choice buttons.
- `Flow`: Views on wrapping lines, spaced with the theme's spacing steps.
- `IconButton`: A button that shows only an icon.
- `StepProgress`: Where someone is in a run of steps, counted from 1: "step 2 of 3".
- `StepDots`: A dot for each step, filled up to the current one.
- `StepBar`: A bar for the bottom of a step-by-step flow, often on top of the keyboard: where the person is, and a button for the next step, which says Done on the last.
- `IndeterminateBar`: A sliding segment for work of unknown length, centred in a 44-point row so VoiceOver's focus can land on it.
- `RowGroup`: Rows on one surface card, a hairline between each, with an optional heading above and a note below, as a group in a settings screen.
- `ValueRow`: A label with its value beside it.
- `ToggleRow`: A setting that's on or off: a title, an optional line about it, and a switch in the theme's primary colour.
- `LinkRow`: A row that opens another screen: a title, the current value if there is one, and a chevron pointing forward (left in right-to-left languages).
- `OptionRow`: One choice in a list where one is picked, such as a language or a sort order: a title, an optional line under it, and a check on the chosen one.
- `EmptyStateView`: What a screen shows when it has nothing yet: a symbol, a title, a line on how to add something, and an optional button that does it.
- `ErrorStateView`: What a screen shows when its content couldn't load: a warning symbol, what went wrong, and Try again.
- `LoadingStateView`: What a screen shows while its content loads: a spinner and what's loading.
- `StatusPill`: A small rounded status beside a title: "Connected", "Not set up", "Needs attention".
- `Toast`: A short message that confirms something happened, optionally with one action such as Undo.
- `ToastView`: How a toast looks: the message in the background colour on a text-coloured bar, an optional symbol before it and an optional action after it, or under it at accessibility text sizes.
- `.toast(…)`: Shows `toast` at the bottom of this view, announces it to VoiceOver, and takes it away after its duration or once its action runs.

### GestureKit

- `EdgeSwipeAlternative`: Another way to do what an edge swipe does, for people who don't swipe: VoiceOver, Switch Control, Voice Control or a pointer.
- `PagerAlternative`: Another way to page than swiping.
- `SwipeToDeleteAlternative`: Another way to delete a row than swiping it.
- `EdgeSwipeAction`: What an edge swipe does, named for its alternatives: the toolbar button's label and icon, and the VoiceOver action.
- `EdgeSwipePhase`: Where an edge swipe has got to, for a view that follows the finger (a menu sliding in).
- `.edgeSwipe(…)`: Runs `perform` when a swipe that starts in the strip along the leading edge (`EdgeSwipeRules.strip`) goes through: carried past 30% of the width, or flicked.
- `Pager`: Items shown one at a time, paged with a sideways drag.
- `SwipeToDeleteRow`: A row that a short swipe toward the leading edge parks on a Delete button, and a long swipe deletes.

### LocalizationKit

- `AppLanguage`: A language an app ships, named in itself ("Español", "日本語"), so a person finds their own without reading another.
- `LanguageChoice`: The language a person chose for the app, or nil for System (follow the device).
- `LanguagePicker`: The in-app language list, for a Language screen pushed from Settings.
- `NumberText`: Numbers as text in the app's language: in words ("five minutes"), grouped ("1,234,567"; "12,34,567" in Hindi), or short ("1.7M", "170万").
- `PluralCategory`: A plural form, as String Catalogs name them.
- `PluralRules`: The plural forms of the nine languages, from the Unicode CLDR rules for whole numbers.
<!-- ios-components:components:end -->
