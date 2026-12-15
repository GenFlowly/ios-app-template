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
