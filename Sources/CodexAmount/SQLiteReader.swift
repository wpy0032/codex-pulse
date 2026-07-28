import Foundation
import SQLite3

/// 极简 SQLite 只读查询封装，用于读取 VS Code 系应用的 state.vscdb（ItemTable 键值表）。
enum SQLiteReader {
    enum Failure: LocalizedError {
        case cannotOpen(String)
        case queryFailed

        var errorDescription: String? {
            switch self {
            case .cannotOpen(let path): return "无法打开数据库：\(path)"
            case .queryFailed: return "SQLite 查询失败。"
            }
        }
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    /// 以只读方式打开数据库，查询单个 key 对应的 value（BLOB 或 TEXT）。
    /// 返回原始字节（可能是 `{"type":"Buffer",...}` 文本，也可能是二进制）。
    static func value(forKey key: String, inItemTableAt url: URL) throws -> Data? {
        var db: OpaquePointer?
        let uri = "file:\(url.path)?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw Failure.cannotOpen(url.path)
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let sql = "SELECT value FROM ItemTable WHERE key = ? LIMIT 1;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw Failure.queryFailed
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, key, -1, transient)

        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }

        let columnType = sqlite3_column_type(stmt, 0)
        if columnType == SQLITE_BLOB {
            if let bytes = sqlite3_column_blob(stmt, 0) {
                let count = Int(sqlite3_column_bytes(stmt, 0))
                return Data(bytes: bytes, count: count)
            }
            return Data()
        } else if columnType == SQLITE_TEXT {
            if let cString = sqlite3_column_text(stmt, 0) {
                return Data(String(cString: cString).utf8)
            }
            return Data()
        }
        return nil
    }
}
