import Foundation
import SQLite3

/// 本地 Antigravity 桌面版与 CLI 的生成计数。字段依据项目依赖 CodexBarCore 的
/// AntigravityProtoReader / AntigravityLocalSQLite。只解码用量、关联 ID 和时间。
enum AntigravityTokens {
    private enum Failure: Error { case invalid, unreadable }
    private typealias Bytes = UnsafeRawBufferPointer
    private struct Generation {
        var row: Int64
        var step: Data?, bot: Data?, response: Data?, date: Date?
        var fresh: Int64 = 0, cached: Int64 = 0, answer: Int64 = 0, reasoning: Int64 = 0
    }
    private struct Match: Hashable { let step: Data; let bot: Data }
    private struct Snapshot: Equatable {
        let size: UInt64, inode: UInt64
        let modified: Date
        init?(_ path: String) {
            guard let a = try? FileManager.default.attributesOfItem(atPath: path),
                  (a[.type] as? FileAttributeType) == .typeRegular,
                  let size = a[.size] as? NSNumber, let inode = a[.systemFileNumber] as? NSNumber,
                  let date = a[.modificationDate] as? Date else { return nil }
            self.size = size.uint64Value
            self.inode = inode.uint64Value
            modified = date
        }
    }

    static func scan(home: URL, emit: (String, Date, Int64, Int64, Int64) -> Void) throws {
        let fm = FileManager.default
        var incomplete = false
        for folder in ["antigravity", "antigravity-cli"] {
            let root = home.appendingPathComponent(".gemini/\(folder)/conversations", isDirectory: true)
            guard fm.fileExists(atPath: root.path) else { continue }
            let files = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            for file in files where file.pathExtension == "db" {
                try Task.checkCancellation()
                guard !TokenLines.unchanged(file), let before = Snapshot(file.path) else { continue }
                let wal = file.path + "-wal", shm = file.path + "-shm"
                let active = fm.fileExists(atPath: wal)
                guard active == fm.fileExists(atPath: shm), !fm.fileExists(atPath: file.path + "-journal") else { continue }
                let oldWal = Snapshot(wal)
                guard !active || (oldWal != nil && Snapshot(shm) != nil) else { continue }
                do {
                    let (rows, complete) = try read(file, active: active)
                    let unchanged = Snapshot(file.path) == before && oldWal == Snapshot(wal)
                    // 静态库没有锁。若读取期间文件发生变化，放弃本轮并等下一次。
                    guard active || (unchanged && !fm.fileExists(atPath: wal)) else { continue }
                    let session = file.deletingPathExtension().lastPathComponent
                    for g in rows {
                        guard let date = g.date else { continue }
                        let key = g.response.map { "r" + $0.base64EncodedString() } ?? "i\(g.row)"
                        emit(session + ":" + key, date, g.fresh + g.cached, g.answer + g.reasoning, g.cached)
                    }
                    if unchanged && complete { TokenLines.markScanned(file) }
                    if !complete { incomplete = true }
                } catch { incomplete = true }
            }
        }
        if incomplete { throw Failure.unreadable }
    }

    private static func read(_ file: URL, active: Bool) throws -> ([Generation], Bool) {
        var handle: OpaquePointer?
        defer { if let handle { sqlite3_close(handle) } }
        // 已关闭的 WAL 库用 immutable，避免在来源目录中创建 -wal / -shm。
        let uri = file.absoluteString + (active ? "?mode=ro" : "?mode=ro&immutable=1")
        guard sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db = handle else { throw Failure.unreadable }
        sqlite3_busy_timeout(db, 80)
        sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 64 * 1024 * 1024 + 4096)
        guard sqlite3_exec(db, "PRAGMA trusted_schema=OFF; BEGIN", nil, nil, nil) == SQLITE_OK else {
            throw Failure.unreadable
        }
        var items: [Generation] = []
        var valid = true
        try query(db, "SELECT idx, data FROM main.gen_metadata NOT INDEXED") { idx, data in
            guard let g = try? generation(idx, data) else { valid = false; return }
            if g.fresh + g.cached + g.answer + g.reasoning > 0 { items.append(g) }
        }
        guard items.contains(where: { $0.date == nil }) else { return (items, valid) }
        // 同一个 step 可能有多轮生成。优先按 (step, bot) 唯一匹配，时间冲突时不推测。
        var times = [Match: Date](), conflicts = Set<Match>()
        try query(db, "SELECT idx, metadata FROM main.steps NOT INDEXED") { _, data in
            var uuid: Data?, bot: Data?, date: Date?
            do {
                try fields(data) { key, _, bytes in
                    switch key {
                    case 1: date = try timestamp(bytes)
                    case 9: try fields(bytes) { k, _, b in if k == 7 { bot = id(b) } }
                    case 12: uuid = id(bytes)
                    default: break
                    }
                }
            } catch { return }
            guard let uuid, let date else { return }
            for botID in [Data(), bot].compactMap({ $0 }) {
                let key = Match(step: uuid, bot: botID)
                if let prior = times[key], prior != date { conflicts.insert(key) }
                else { times[key] = date }
            }
        }
        for i in items.indices where items[i].date == nil {
            guard let step = items[i].step else { valid = false; continue }
            let pair = Match(step: step, bot: items[i].bot ?? Data())
            let fallback = Match(step: step, bot: Data())
            if !conflicts.contains(pair) {
                items[i].date = times[pair] ?? (conflicts.contains(fallback) ? nil : times[fallback])
            }
            if items[i].date == nil { valid = false }
        }
        return (items, valid)
    }

    private static func query(_ db: OpaquePointer, _ sql: String, _ row: (Int64, Bytes) -> Void) throws {
        var s: OpaquePointer?
        defer { sqlite3_finalize(s) }
        guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK, let s else { throw Failure.unreadable }
        while true {
            let result = sqlite3_step(s)
            if result == SQLITE_DONE { return }
            guard result == SQLITE_ROW else { throw Failure.unreadable }
            guard sqlite3_column_type(s, 0) == SQLITE_INTEGER, sqlite3_column_type(s, 1) == SQLITE_BLOB,
                  let pointer = sqlite3_column_blob(s, 1) else { continue }
            row(sqlite3_column_int64(s, 0), Bytes(start: pointer, count: Int(sqlite3_column_bytes(s, 1))))
        }
    }

    private static func id(_ bytes: Bytes) -> Data? {
        guard (1...512).contains(bytes.count) else { return nil }
        return Data(bytes)
    }

    private static func generation(_ row: Int64, _ data: Bytes) throws -> Generation {
        var g = Generation(row: row)
        try fields(data) { root, _, part in
            if root == 4 { g.step = id(part) }
            guard root == 1 else { return }
            try fields(part) { key, _, nested in
                if key == 9 {
                    try fields(nested) { subkey, _, b in if subkey == 4 { g.date = try timestamp(b) } }
                }
                guard key == 4 else { return }
                try fields(nested) { field, number, bytes in
                    if field == 7 { g.bot = id(bytes) }
                    if field == 11 { g.response = id(bytes) }
                    guard field == 2 || field == 5 || field == 9 || field == 10 else { return }
                    guard let number, number <= UInt64(Int32.max) else { throw Failure.invalid }
                    switch field {
                    case 2: g.fresh = Int64(number)
                    case 5: g.cached = Int64(number)
                    case 9: g.reasoning = Int64(number)
                    default: g.answer = Int64(number)
                    }
                }
            }
        }
        return g
    }

    private static func timestamp(_ data: Bytes) throws -> Date? {
        var seconds: UInt64 = 0, nanos: UInt64 = 0
        try fields(data) { key, n, _ in
            if key == 1 { seconds = n ?? 0 }
            if key == 2 { nanos = n ?? 0 }
        }
        guard (1...253_402_300_799).contains(seconds), nanos < 1_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: Double(seconds) + Double(nanos) / 1e9)
    }

    /// 跳过不需要的字段，直接在 SQLite 当前行的只读缓冲区上解码。
    private static func fields(_ bytes: Bytes, _ visit: (Int, UInt64?, Bytes) throws -> Void) throws {
        var cursor = 0
        func integer() throws -> UInt64 {
            var value: UInt64 = 0
            for i in 0..<10 {
                guard cursor < bytes.count else { throw Failure.invalid }
                let b = bytes[cursor]
                cursor += 1
                guard i < 9 || b <= 1 else { throw Failure.invalid }
                value |= UInt64(b & 127) << (i * 7)
                if b < 128 { return value }
            }
            throw Failure.invalid
        }
        while cursor < bytes.count {
            let tag = try integer()
            guard tag >= 8, tag <= UInt64(UInt32.max) else { throw Failure.invalid }
            let field = Int(tag >> 3)
            let length: UInt64
            switch tag & 7 {
            case 0: try visit(field, integer(), Bytes(start: nil, count: 0)); continue
            case 1: length = 8
            case 2: length = try integer()
            case 5: length = 4
            default: throw Failure.invalid
            }
            guard length <= UInt64(bytes.count - cursor) else { throw Failure.invalid }
            let end = cursor + Int(length)
            if tag & 7 == 2 { try visit(field, nil, Bytes(rebasing: bytes[cursor..<end])) }
            cursor = end
        }
    }
}
