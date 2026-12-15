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
