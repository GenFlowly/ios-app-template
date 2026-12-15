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
