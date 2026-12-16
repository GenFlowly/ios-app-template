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
