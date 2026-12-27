import Foundation
import SQLite3
import Model

/// A connection is private to its owner. All statement lifetimes are
/// bounded by the same lock, including BEGIN and COMMIT.
final class Database: @unchecked Sendable {
    private let handle: OpaquePointer
    private let lock = NSLock()

    init(url: URL) throws {
        var db: OpaquePointer?
        guard url.isFileURL, sqlite3_open(url.path, &db) == SQLITE_OK, let opened = db else {
            sqlite3_close(db)
            throw ReviewError.storage
        }
        handle = opened
        sqlite3_busy_timeout(opened, 1500)
    }

    deinit { sqlite3_close(handle) }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        try run("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try run("COMMIT")
            return result
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    // Only non-returning statements and single-row lookups are used.
    @discardableResult
    func run(_ sql: String, _ values: [String] = []) throws -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK,
              let stmt = statement else { throw ReviewError.storage }
        defer { sqlite3_finalize(stmt) }
        guard Int(sqlite3_bind_parameter_count(stmt)) == values.count else { throw ReviewError.storage }
        for (index, value) in values.enumerated() {
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(stmt, Int32(index + 1), value, -1, transient) == SQLITE_OK
            else { throw ReviewError.storage }
        }
        switch sqlite3_step(stmt) {
        case SQLITE_DONE: return []
        case SQLITE_ROW:
            return try (0..<sqlite3_column_count(stmt)).map { i in
                guard let text = sqlite3_column_text(stmt, i) else { throw ReviewError.storage }
                return String(cString: text)
            }
        case SQLITE_BUSY, SQLITE_LOCKED: throw ReviewError.busy
        default: throw ReviewError.storage
        }
    }
}
