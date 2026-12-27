import Testing
@testable import PlayerCore

@Test func versionIsNotEmpty() {
    #expect(!PlayerCoreInfo.version.isEmpty)
}
