import Testing
@testable import ConfigKit

@Test func moduleIsNamed() {
    #expect(ConfigKit.name == "ConfigKit")
}
