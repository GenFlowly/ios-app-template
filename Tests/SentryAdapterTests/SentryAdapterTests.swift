import Testing
@testable import SentryAdapter

@Test func moduleIsNamed() {
    #expect(SentryAdapter.name == "SentryAdapter")
    #expect(SentryAdapter.sdkName.hasPrefix("sentry"))
}
