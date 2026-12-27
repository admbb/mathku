import XCTest
@testable import Model

final class StudyTargetTests: XCTestCase {
    func testIdentitySeparatesFocusAndProfile() {
        let p = StableID("learner_a")!, l = StableID("teacher_demo")!, q = StableID("path")!
        let targets: Set<StudyTarget> = [
            .init(profile: p, lineage: l, problem: q, focus: .whole),
            .init(profile: p, lineage: l, problem: q, focus: .part(StableID("p2")!)),
            .init(profile: p, lineage: l, problem: q, focus: .solution(StableID("square")!)),
            .init(profile: StableID("learner_b")!, lineage: l, problem: q, focus: .whole)
        ]
        XCTAssertEqual(targets.count, 4)
        XCTAssertTrue(targets.contains(.init(profile: p, lineage: l, problem: q, focus: .whole)))
    }

    func testStableIDFollowsContract() {
        for id in ["", "A", "1a", "a b", "é", String(repeating: "a", count: 65)] {
            XCTAssertNil(StableID(id), id)
        }
        XCTAssertNotNil(StableID("a_0-z"))
        XCTAssertNotNil(StableID(String(repeating: "a", count: 64)))
    }
}
