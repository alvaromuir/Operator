import Testing
@testable import Operator

struct NewSessionKindTests {
    @Test func sessionsAreAlphabeticalWithTheCloudAgentLast() {
        let kinds = NewSessionKind.offered(hermes: true)
        #expect(kinds.last == .cloudClaude)
        let titles = kinds.dropLast().map(\.title)
        #expect(titles == titles.sorted())
        #expect(kinds.count == NewSessionKind.allCases.count)
    }

    @Test func hermesIsLeftOutWhenItsOff() {
        #expect(NewSessionKind.offered(hermes: false) == NewSessionKind.allCases.filter { $0 != .hermes })
    }
}
