import Foundation
import Model

public struct Attempt: Sendable {
    public let id: StableID
    public let card: ReviewCard
    public let problem: ReviewProblem
    public let prompts: [ReviewProblem.Part]
}

/// One actor per window. Store calls are synchronous transactions so an
/// attempt cannot be replaced while its write is in flight.
public actor ReviewSession {
    private let catalog: ReviewCatalog
    private let store: any StudyStore
    private let protectionEnabled: Bool
    private var clock: ReviewClock
    private var activeSince: Double?
    private var current: Attempt?
    private var last: Receipt?
    private var previous: Attempt?

    public init(catalog: ReviewCatalog, store: any StudyStore, protectionEnabled: Bool = true) {
        self.catalog = catalog
        self.store = store
        self.protectionEnabled = protectionEnabled
        clock = ReviewClock(protectionEnabled: protectionEnabled)
    }

    public func ensureCard(problem id: StableID, revision: Int64, focus: Focus) throws -> ReviewCard {
        let problem = try catalog.read(id, revision: revision)
        _ = try problem.prompts(for: focus)
        let target = StudyTarget(profile: store.profile, lineage: catalog.lineage, problem: id, focus: focus)
        return try store.ensureCard(target, revision: revision)
    }

    public func start(problem id: StableID, revision: Int64, focus: Focus) throws -> Attempt {
        let card = try ensureCard(problem: id, revision: revision, focus: focus)
        let problem = try catalog.read(id, revision: card.revision)
        return begin(card, problem, try problem.prompts(for: focus))
    }

    private func begin(_ card: ReviewCard, _ problem: ReviewProblem, _ prompts: [ReviewProblem.Part]) -> Attempt {
        let attempt = Attempt(id: StableID("a_" + UUID().uuidString.lowercased())!,
                              card: card, problem: problem, prompts: prompts)
        clock = ReviewClock(protectionEnabled: protectionEnabled)
        activeSince = nil
        current = attempt
        return attempt
    }

    public func foreground(_ id: StableID, active: Bool, at seconds: Double) {
        guard current?.id == id, seconds.isFinite, seconds >= 0 else { return }
        if active && activeSince == nil {
            activeSince = seconds
            clock.enterForeground(at: seconds)
        } else if !active, let start = activeSince, seconds >= start {
            clock.leaveForeground(at: seconds)
            activeSince = nil
        }
    }

    public func remaining(_ id: StableID, at seconds: Double) -> Double? {
        guard current?.id == id else { return nil }
        return clock.remaining(at: seconds)
    }

    public func permits(_ id: StableID, _ rating: Rating, at seconds: Double) -> Bool {
        guard current?.id == id, let start = activeSince, seconds.isFinite, seconds >= start else { return false }
        return clock.permits(rating, at: seconds)
    }

    public func rate(_ id: StableID, _ rating: Rating, at seconds: Double,
                     occurredMs: Int64, opId: StableID) throws -> Receipt {
        if let last, last.command.opId == opId {
            guard last.command.attemptId == id, last.command.rating == rating,
                  last.command.occurredMs == occurredMs else { throw ReviewError.operationConflict }
            return last
        }
        guard let attempt = current, attempt.id == id, occurredMs > 0 else { throw ReviewError.invalidAttempt }
        guard permits(id, rating, at: seconds) else { throw ReviewError.locked }
        let result = try store.commit(RatingCommand(attempt, rating: rating, opId: opId, occurredMs: occurredMs))
        last = result
        previous = attempt
        current = nil
        activeSince = nil
        return result
    }

    public func undo(_ receipt: Receipt, occurredMs: Int64) throws -> Attempt {
        guard last == receipt, let previous, occurredMs >= receipt.command.occurredMs
        else { throw ReviewError.invalidAttempt }
        let card = try store.undo(receipt, occurredMs: occurredMs)
        last = nil
        self.previous = nil
        return begin(card, previous.problem, previous.prompts)
    }
}
