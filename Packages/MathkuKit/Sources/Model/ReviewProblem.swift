extension StableID: Decodable {
    public init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        guard let id = StableID(try box.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "Invalid ID")
        }
        self = id
    }
}

/// Read-only projection of vetted content. No executable scene payload.
public struct ReviewProblem: Decodable, Sendable {
    public struct Part: Decodable, Sendable {
        public let id: StableID
        public let prompt: String
    }

    public struct Solution: Decodable, Sendable {
        public let id: StableID
        public let partIds: [StableID]
        public let label, hint, proof, pitfall: String
        public let steps: [String]
    }

    public struct Scene: Decodable, Sendable {
        public let alt: String
    }

    public let id: StableID
    public let revision: Int64
    public let title, stem: String
    public let parts: [Part]
    public let solutions: [Solution]
    public let scene: Scene?

    public func prompts(for focus: Focus) throws -> [Part] {
        switch focus {
        case .whole: return parts
        case .part(let id):
            guard let part = parts.first(where: { $0.id == id }) else { throw ReviewError.notFound }
            return [part]
        case .solution(let id):
            guard let solution = solutions.first(where: { $0.id == id }) else { throw ReviewError.notFound }
            return solution.partIds.isEmpty ? parts : parts.filter { solution.partIds.contains($0.id) }
        }
    }
}

public struct ReviewCatalog: Decodable, Sendable {
    public let lineage: StableID
    public let problems: [ReviewProblem]
    public let version: Int
    public let release: Int

    public func read(_ id: StableID, revision: Int64) throws -> ReviewProblem {
        guard version == 1 else { throw ReviewError.unsupported }
        guard let problem = problems.first(where: { $0.id == id && $0.revision == revision })
        else { throw ReviewError.notFound }
        return problem
    }
}

public enum ReviewError: Error, Equatable {
    case invalidContent, unsupported, notFound, staleVersion, invalidAttempt
    case locked, operationConflict, storage, busy
}
