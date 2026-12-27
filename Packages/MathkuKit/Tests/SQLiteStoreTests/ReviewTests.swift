import Foundation
import XCTest
import FileExchange
import Model
import SQLiteStore
import Study

final class ReviewTests: XCTestCase {
    func testThreeCardsAndUndo() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let catalog = try SeedDeck.load()
        let problem = try catalog.read(StableID("path")!, revision: 1)
        XCTAssertEqual(problem.solutions.count, 3)
        let profile = StableID("alpha")!
        let store = try SQLiteStudyStore(url: url, profile: profile)
        let session = ReviewSession(catalog: catalog, store: store)
        let other = ReviewSession(catalog: catalog, store: store)
        let stale = try await other.start(problem: problem.id, revision: 1, focus: .whole)
        await other.foreground(stale.id, active: true, at: 0)
        let cases: [(Focus, Rating)] = [(.whole, .again), (.part(StableID("p2")!), .hard),
                                        (.solution(StableID("square")!), .good)]
        var cards = Set<StableID>()
        var receipts = [Receipt]()
        for (focus, rating) in cases {
            let a = try await session.start(problem: problem.id, revision: 1, focus: focus)
            XCTAssertEqual(a.prompts.count, focus == .whole ? 2 : 1)
            cards.insert(a.card.id)
            await session.foreground(a.id, active: true, at: 0)
            await session.foreground(a.id, active: false, at: 5)
            await session.foreground(a.id, active: true, at: 10)
            let op = StableID("op_" + String(rating.rawValue))!
            do {
                _ = try await session.rate(a.id, .good, at: 19, occurredMs: 100, opId: op)
                XCTFail("Good at 14 foreground seconds")
            } catch ReviewError.locked {}
            let receipt = try await session.rate(a.id, rating, at: 20, occurredMs: 101, opId: op)
            receipts.append(receipt)
            XCTAssertEqual(try store.commit(receipt.command), receipt)
        }
        XCTAssertEqual(cards.count, 3)
        XCTAssertEqual(try store.effectiveCount(), 3)
        do {
            _ = try await other.rate(stale.id, .hard, at: 1, occurredMs: 102, opId: StableID("second")!)
            XCTFail("Stale window submitted")
        } catch ReviewError.staleVersion {}
        let fresh = try await session.undo(receipts[2], occurredMs: 103)
        XCTAssertEqual(fresh.card.version, 2)
        XCTAssertNotEqual(fresh.id, receipts[2].command.attemptId)
        XCTAssertThrowsError(try store.undo(receipts[2], occurredMs: 104))
        let reopened = try SQLiteStudyStore(url: url, profile: profile)
        XCTAssertEqual(try reopened.effectiveCount(), 2)
        let isolated = try SQLiteStudyStore(url: url, profile: StableID("beta")!)
        XCTAssertEqual(try isolated.effectiveCount(), 0)
        XCTAssertThrowsError(try isolated.commit(receipts[0].command))
    }
}
