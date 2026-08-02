import XCTest
@testable import QuantuxCore

final class BehaviorEngineTests: XCTestCase {
    func testDoNotDisturbSleepsAfterTwoMinutes() {
        var random = SeededRandomNumberGenerator(seed: 7)
        let behavior = BehaviorEngine().nextBehavior(
            context: BehaviorContext(
                intensity: .lively,
                isDoNotDisturb: true,
                hour: 14,
                secondsSinceInteraction: 121
            ),
            using: &random
        )
        XCTAssertEqual(behavior, .sleep)
    }

    func testBondNeverDecaysAndUsesExpectedGains() {
        var profile = PetProfile()
        profile.record(.pet)
        profile.record(.chat)
        profile.record(.treat)
        XCTAssertEqual(profile.bondPoints, 6)
        XCTAssertEqual(profile.interactionCounts[.chat], 1)
    }

    func testSnapshotCapsConversationAndMemories() {
        let turns = (0..<20).map { ChatTurn(role: .user, content: "\($0)") }
        let memories = (0..<12).map { MemoryNote(content: "\($0)") }
        let snapshot = PetSnapshot(recentTurns: turns, memories: memories)
        XCTAssertEqual(snapshot.recentTurns.count, 12)
        XCTAssertEqual(snapshot.recentTurns.first?.content, "8")
        XCTAssertEqual(snapshot.memories.count, 8)
    }

    func testAnimationManifestDecodes() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/AnimationManifest.json")
        let manifest = try JSONDecoder().decode(AnimationManifest.self, from: Data(contentsOf: url))
        XCTAssertEqual(manifest.columns, 8)
        XCTAssertEqual(manifest.rows, 9)
        XCTAssertEqual(manifest.clips.count, 17)
        XCTAssertTrue(manifest.clips.allSatisfy { $0.row < manifest.rows && $0.frames.allSatisfy { $0 < manifest.columns } })
    }
}

final class PetReplyParserTests: XCTestCase {
    func testParsesTaggedReply() {
        XCTAssertEqual(
            PetReplyParser.parse("[happy] 你好呀！"),
            PetReply(reply: "你好呀！", emotion: .happy)
        )
    }

    func testFallsBackToPlainText() {
        XCTAssertEqual(
            PetReplyParser.parse("当然可以，我们接着聊。"),
            PetReply(reply: "当然可以，我们接着聊。", emotion: .neutral)
        )
    }

    func testStillAcceptsLegacyJSON() {
        XCTAssertEqual(
            PetReplyParser.parse(#"{"reply":"喵。","emotion":"curious"}"#),
            PetReply(reply: "喵。", emotion: .curious)
        )
    }

    func testRejectsEmptyOutput() {
        XCTAssertNil(PetReplyParser.parse("  \n"))
    }
}

final class SearchIntentTests: XCTestCase {
    func testRecognizesExplicitChineseSearch() {
        XCTAssertTrue(SearchIntent.matches("帮我查一下今天上海的天气"))
    }

    func testRecognizesEnglishFreshnessRequest() {
        XCTAssertTrue(SearchIntent.matches("Find the latest Swift release"))
    }

    func testLeavesOrdinaryConversationOffline() {
        XCTAssertFalse(SearchIntent.matches("我今天有点累，陪我聊聊"))
    }
}
