/// Stable identity of a learner's target. A content revision and a deck are
/// deliberately absent: neither should create a second card for the target.
public struct StudyTarget: Hashable, Sendable {
    public let profile: StableID
    public let lineage: StableID
    public let problem: StableID
    public let focus: Focus

    public init(profile: StableID, lineage: StableID, problem: StableID, focus: Focus) {
        self.profile = profile
        self.lineage = lineage
        self.problem = problem
        self.focus = focus
    }
}

public struct StableID: Hashable, Sendable {
    public let value: String

    public init?(_ value: String) {
        let bytes = Array(value.utf8)
        guard (1...64).contains(bytes.count), let first = bytes.first,
              (97...122).contains(first), bytes.dropFirst().allSatisfy({
                  (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
              }) else { return nil }
        self.value = value
    }
}

public enum Focus: Hashable, Sendable {
    case whole
    case part(StableID)
    case solution(StableID)
}

public enum Rating: Int, Sendable {
    case again = 1
    case hard = 2
    case good = 3
}
