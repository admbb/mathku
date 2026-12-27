import Model

public struct ReviewCard: Sendable, Equatable {
    public let id: StableID
    public let target: StudyTarget
    public let revision, epoch, version: Int64

    public init(id: StableID, target: StudyTarget, revision: Int64, epoch: Int64, version: Int64) {
        self.id = id
        self.target = target
        self.revision = revision
        self.epoch = epoch
        self.version = version
    }
}

public struct RatingCommand: Sendable, Equatable {
    public let version = 1
    public let profile, cardId, attemptId, opId: StableID
    public let epoch, revision, expectedVersion, occurredMs: Int64
    public let rating: Rating

    init(_ attempt: Attempt, rating: Rating, opId: StableID, occurredMs: Int64) {
        profile = attempt.card.target.profile
        cardId = attempt.card.id
        attemptId = attempt.id
        epoch = attempt.card.epoch
        revision = attempt.card.revision
        expectedVersion = attempt.card.version
        self.opId = opId
        self.occurredMs = occurredMs
        self.rating = rating
    }
}

public struct Receipt: Sendable, Equatable {
    public let command: RatingCommand
    public var version: Int64 { command.expectedVersion + 1 }
    public init(command: RatingCommand) { self.command = command }
}

public protocol StudyStore: Sendable {
    var profile: StableID { get }
    func ensureCard(_ target: StudyTarget, revision: Int64) throws -> ReviewCard
    func commit(_ command: RatingCommand) throws -> Receipt
    func undo(_ receipt: Receipt, occurredMs: Int64) throws -> ReviewCard
    func effectiveCount() throws -> Int64
}
