import Foundation
import SQLite3

struct DatabaseError: LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

enum SQLValue {
    case null
    case int(Int64)
    case text(String)
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class Statement {
    private let db: OpaquePointer
    private let stmt: OpaquePointer

    init(db: OpaquePointer, sql: String) throws {
        var pointer: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &pointer, nil)
        guard rc == SQLITE_OK, let pointer else {
            let message = String(cString: sqlite3_errmsg(db))
            if let pointer {
                sqlite3_finalize(pointer)
            }
            throw DatabaseError(message: message)
        }
        self.db = db
        self.stmt = pointer
    }

    deinit {
        sqlite3_finalize(stmt)
    }

    func bind(_ values: [SQLValue]) throws {
        sqlite3_reset(stmt)
        sqlite3_clear_bindings(stmt)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let rc: Int32
            switch value {
            case .null:
                rc = sqlite3_bind_null(stmt, index)
            case .int(let number):
                rc = sqlite3_bind_int64(stmt, index, number)
            case .text(let string):
                rc = string.withCString { sqlite3_bind_text(stmt, index, $0, -1, sqliteTransient) }
            }
            guard rc == SQLITE_OK else {
                throw DatabaseError(message: String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    @discardableResult
    func step() throws -> Bool {
        let rc = sqlite3_step(stmt)
        switch rc {
        case SQLITE_ROW:
            return true
        case SQLITE_DONE:
            return false
        default:
            throw DatabaseError(message: String(cString: sqlite3_errmsg(db)))
        }
    }

    func reset() {
        sqlite3_reset(stmt)
        sqlite3_clear_bindings(stmt)
    }

    func int(_ index: Int32) -> Int64 {
        sqlite3_column_int64(stmt, index)
    }

    func text(_ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: pointer)
    }

    func isNull(_ index: Int32) -> Bool {
        sqlite3_column_type(stmt, index) == SQLITE_NULL
    }
}

final class Database {
    private let handle: OpaquePointer
    let path: String

    init(path: String) throws {
        self.path = path
        var pointer: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(path, &pointer, flags, nil)
        guard rc == SQLITE_OK, let pointer else {
            let message = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "باز کردن پایگاه داده ناموفق بود"
            if let pointer {
                _ = sqlite3_close(pointer)
            }
            throw DatabaseError(message: message)
        }
        self.handle = pointer
        _ = sqlite3_busy_timeout(handle, 3000)
        try configure()
        try migrate()
    }

    convenience init() throws {
        let url = try Database.defaultURL()
        try self.init(path: url.path)
    }

    deinit {
        _ = sqlite3_close(handle)
    }

    static func defaultURL() throws -> URL {
        let manager = FileManager.default
        let support = try manager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = support.appendingPathComponent("TaskMap", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("taskmap.sqlite")
    }

    private func configure() throws {
        try exec("PRAGMA foreign_keys = ON;")
        try exec("PRAGMA journal_mode = WAL;")
    }

    private func migrate() throws {
        let version = try userVersion()
        if version < 1 {
            try transaction {
                try exec(Database.schemaV1)
                try exec("PRAGMA user_version = 1;")
            }
        }
        if version < 2 {
            try transaction {
                try exec("ALTER TABLE tasks ADD COLUMN weekdays TEXT;")
                try exec("PRAGMA user_version = 2;")
            }
        }
    }

    private static let schemaV1 = """
    CREATE TABLE IF NOT EXISTS tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, type TEXT NOT NULL DEFAULT 'once', start_date TEXT NOT NULL, end_date TEXT, created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP));
    CREATE TABLE IF NOT EXISTS task_completions (task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, date TEXT NOT NULL, PRIMARY KEY (task_id, date));
    CREATE INDEX IF NOT EXISTS completions_date_idx ON task_completions(date);
    CREATE TABLE IF NOT EXISTS task_exclusions (task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, date TEXT NOT NULL, PRIMARY KEY (task_id, date));
    CREATE INDEX IF NOT EXISTS exclusions_date_idx ON task_exclusions(date);
    CREATE TABLE IF NOT EXISTS task_events (task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, date TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (task_id, date));
    """

    func exec(_ sql: String) throws {
        var errorPointer: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(handle, sql, nil, nil, &errorPointer)
        if rc != SQLITE_OK {
            let message = errorPointer.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(handle))
            sqlite3_free(errorPointer)
            throw DatabaseError(message: message)
        }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try exec("BEGIN IMMEDIATE;")
        do {
            let result = try body()
            try exec("COMMIT;")
            return result
        } catch {
            _ = try? exec("ROLLBACK;")
            throw error
        }
    }

    func prepare(_ sql: String) throws -> Statement {
        try Statement(db: handle, sql: sql)
    }

    @discardableResult
    func run(_ sql: String, _ binds: [SQLValue] = []) throws -> Int {
        let statement = try prepare(sql)
        try statement.bind(binds)
        _ = try statement.step()
        return Int(sqlite3_changes(handle))
    }

    func query<T>(_ sql: String, _ binds: [SQLValue] = [], map: (Statement) throws -> T) throws -> [T] {
        let statement = try prepare(sql)
        try statement.bind(binds)
        var rows: [T] = []
        while try statement.step() {
            rows.append(try map(statement))
        }
        return rows
    }

    var lastInsertRowID: Int64 {
        sqlite3_last_insert_rowid(handle)
    }

    func userVersion() throws -> Int {
        let statement = try prepare("PRAGMA user_version;")
        guard try statement.step() else { return 0 }
        return Int(statement.int(0))
    }
}
