import Foundation
import Model
import Study

public final class SQLiteStudyStore: StudyStore {
    public let profile: StableID
    private let db: Database

    public init(url: URL, profile: StableID) throws {
        let connection = try Database(url: url)
        self.profile = profile
        db = connection
        try connection.run("PRAGMA foreign_keys=ON")
        try connection.transaction {
            let version = try connection.run("PRAGMA user_version")
            let app = try connection.run("PRAGMA application_id")
            if version == ["0"], app == ["0"] {
                guard try connection.run("SELECT count(*) FROM sqlite_master") == ["0"]
                else { throw ReviewError.unsupported }
                try connection.run(ReviewSQL.cards)
                try connection.run(ReviewSQL.events)
                try connection.run("PRAGMA application_id=1296781906")
                try connection.run("PRAGMA user_version=1")
            } else if version != ["1"] || app != ["1296781906"] {
                throw ReviewError.unsupported
            }
        }
    }

    private func key(_ target: StudyTarget) -> [String] {
        let prefix = [profile.value, target.lineage.value, target.problem.value]
        switch target.focus {
        case .whole: return prefix + ["whole", ""]
        case .part(let id): return prefix + ["part", id.value]
        case .solution(let id): return prefix + ["solution", id.value]
        }
    }

    public func ensureCard(_ target: StudyTarget, revision: Int64) throws -> ReviewCard {
        guard target.profile == profile, revision > 0 else { throw ReviewError.invalidAttempt }
        return try db.transaction {
            let fields = key(target)
            try db.run(ReviewSQL.create, ["c_" + UUID().uuidString.lowercased()] + fields + [String(revision)])
            let row = try db.run(ReviewSQL.find, fields)
            guard row.count == 4, let id = StableID(row[0]), let epoch = Int64(row[2]),
                  let version = Int64(row[3]) else { throw ReviewError.storage }
            guard Int64(row[1]) == revision else { throw ReviewError.staleVersion }
            return ReviewCard(id: id, target: target, revision: revision, epoch: epoch, version: version)
        }
    }

    private func identity(_ c: RatingCommand) -> [String] {
        [profile.value, c.cardId.value, String(c.epoch), String(c.revision)]
    }

    private func payload(_ c: RatingCommand) -> [String] {
        identity(c) + [c.attemptId.value, String(c.expectedVersion), String(c.rating.rawValue), String(c.occurredMs)]
    }

    private func advance(_ c: RatingCommand, expected: Int64) throws {
        try db.run(ReviewSQL.advance, identity(c) + [String(expected)])
        guard try db.run("SELECT changes()") == ["1"] else { throw ReviewError.staleVersion }
    }

    public func commit(_ command: RatingCommand) throws -> Receipt {
        guard command.profile == profile else { throw ReviewError.invalidAttempt }
        return try db.transaction {
            let op = [command.opId.value]
            let existing = try db.run(ReviewSQL.lookup, op)
            if existing.isEmpty {
                try advance(command, expected: command.expectedVersion)
                try db.run(ReviewSQL.rate, op + payload(command))
            } else if existing != payload(command) {
                throw ReviewError.operationConflict
            }
            return Receipt(command: command)
        }
    }

    public func undo(_ receipt: Receipt, occurredMs: Int64) throws -> ReviewCard {
        let c = receipt.command
        guard c.profile == profile, occurredMs >= c.occurredMs else { throw ReviewError.invalidAttempt }
        return try db.transaction {
            guard try db.run(ReviewSQL.latest, [profile.value]) == [c.opId.value],
                  try db.run(ReviewSQL.lookup, [c.opId.value]) == payload(c)
            else { throw ReviewError.staleVersion }
            try advance(c, expected: receipt.version)
            let op = "u_" + UUID().uuidString.lowercased()
            let fields = [String(receipt.version), String(occurredMs), c.opId.value]
            try db.run(ReviewSQL.undo, [op] + identity(c) + fields)
            let row = try db.run("SELECT lineage,problem,kind,target FROM review_card WHERE id=? AND profile=?",
                                 [c.cardId.value, profile.value])
            guard row.count == 4, let lineage = StableID(row[0]), let problem = StableID(row[1])
            else { throw ReviewError.storage }
            let focus: Focus
            if row[2] == "whole" { focus = .whole }
            else if let id = StableID(row[3]) { focus = row[2] == "part" ? .part(id) : .solution(id) }
            else { throw ReviewError.storage }
            let target = StudyTarget(profile: profile, lineage: lineage, problem: problem, focus: focus)
            return ReviewCard(id: c.cardId, target: target, revision: c.revision, epoch: c.epoch,
                              version: receipt.version + 1)
        }
    }

    public func effectiveCount() throws -> Int64 {
        try db.transaction {
            guard let value = try db.run(ReviewSQL.count, [profile.value]).first,
                  let count = Int64(value) else { throw ReviewError.storage }
            return count
        }
    }
}
