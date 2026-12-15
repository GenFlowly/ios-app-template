<!-- template:releases:start -->
## Releases (from the iOS app template; a template upgrade rewrites this block)

- Never set a build number or a version by hand. Raise `MARKETING_VERSION` in the Xcode project only to start a new
  minor or major version; the lanes take the next patch and build number from App Store Connect.
- A push to `development` uploads to TestFlight for internal testers. A push to `main` uploads to TestFlight and
  prepares the App Store version draft. A person submits for review in App Store Connect.
- Never commit secrets or signing files. CI writes `BuildSettings/CI.xcconfig` from the repository's secrets.
<!-- template:releases:end -->
