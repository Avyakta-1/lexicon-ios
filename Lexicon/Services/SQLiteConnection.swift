import Foundation
import SQLite3

public enum SQLiteError: LocalizedError, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case databaseNotFound

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): "Failed to open SQLite database: \(msg)"
        case .prepareFailed(let msg): "SQLite prepare error: \(msg)"
        case .stepFailed(let msg): "SQLite execution error: \(msg)"
        case .databaseNotFound: "Bundled dictionary database could not be found."
        }
    }
}

/// Minimal, zero-dependency C SQLite3 wrapper intended to be owned by a Swift actor.
final class SQLiteConnection {
    private var db: OpaquePointer?

    init(path: String, readOnly: Bool) throws {
        let flags: Int32 = readOnly
            ? (SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX)
            : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX)
        var handle: OpaquePointer?
        let rc = sqlite3_open_v2(path, &handle, flags, nil)
        guard rc == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "code \(rc)"
            if let handle { sqlite3_close(handle) }
            throw SQLiteError.openFailed(message)
        }
        self.db = handle
        if readOnly {
            sqlite3_exec(handle, "PRAGMA query_only = ON; PRAGMA cache_size = -16000;", nil, nil, nil)
        } else {
            sqlite3_exec(handle, "PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA synchronous = NORMAL;", nil, nil, nil)
        }
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    func execute(_ sql: String) throws {
        guard let db else { return }
        var errMsg: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &errMsg)
        if rc != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
            sqlite3_free(errMsg)
            throw SQLiteError.stepFailed(msg)
        }
    }

    func withStatement<T>(_ sql: String, _ body: (SQLiteStatement) throws -> T) throws -> T {
        guard let db else { throw SQLiteError.openFailed("Connection closed") }
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let stmt else {
            throw SQLiteError.prepareFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        let wrapper = SQLiteStatement(stmt: stmt, db: db)
        return try body(wrapper)
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try body()
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class SQLiteStatement {
    let stmt: OpaquePointer
    let db: OpaquePointer

    init(stmt: OpaquePointer, db: OpaquePointer) {
        self.stmt = stmt
        self.db = db
    }

    func bind(_ value: String?, at index: Int32) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    func bind(_ value: Int?, at index: Int32) {
        if let value {
            sqlite3_bind_int64(stmt, index, Int64(value))
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    func bind(_ value: Double?, at index: Int32) {
        if let value {
            sqlite3_bind_double(stmt, index, value)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    func step() throws -> Bool {
        let rc = sqlite3_step(stmt)
        if rc == SQLITE_ROW { return true }
        if rc == SQLITE_DONE { return false }
        throw SQLiteError.stepFailed(String(cString: sqlite3_errmsg(db)))
    }

    func reset() {
        sqlite3_reset(stmt)
        sqlite3_clear_bindings(stmt)
    }

    func int(at col: Int32) -> Int {
        Int(sqlite3_column_int64(stmt, col))
    }

    func optionalInt(at col: Int32) -> Int? {
        sqlite3_column_type(stmt, col) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(stmt, col))
    }

    func double(at col: Int32) -> Double {
        sqlite3_column_double(stmt, col)
    }

    func string(at col: Int32) -> String {
        guard let ptr = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: ptr)
    }

    func optionalString(at col: Int32) -> String? {
        guard sqlite3_column_type(stmt, col) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, col) else { return nil }
        return String(cString: ptr)
    }
}
