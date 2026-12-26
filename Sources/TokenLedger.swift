import Foundation
import SQLite3
import CryptoKit

typealias TokenEmit = (String, Date, Int64, Int64, Int64) -> Void
enum TokenTool: String, CaseIterable, Identifiable {
    case codex, workbuddy, antigravity, copilot, claude, codebuddy, opencode, openclaw
    var id: String { rawValue }
    var title: String {
        switch self {
        case .codex: return "Codex"
        case .workbuddy: return "WorkBuddy"
        case .antigravity: return "Antigravity"
        case .copilot: return "GitHub Copilot"
        case .claude: return "Claude Code"
        case .codebuddy: return "CodeBuddy"
        case .opencode: return "OpenCode"
        case .openclaw: return "OpenClaw"
        }
    }
    var source: String {
        switch self {
        case .codex: return "本机 Codex 会话与归档，含压缩记录及子代理"
        case .workbuddy: return "WorkBuddy 本机项目及子代理的请求记录"
        case .antigravity: return "Antigravity 桌面端与 CLI 本地生成记录"
        case .copilot: return "本机 Copilot 会话的逐次用量，未含无记录的编辑器请求"
        case .claude: return "Claude Code 本机项目会话，缓存读写已归入输入"
        case .codebuddy: return "CodeBuddy 本机项目的请求记录"
        case .opencode: return "OpenCode 的本地助手消息，输出含推理"
        case .openclaw: return "OpenClaw 本地代理会话，输入含缓存读写"
        }
    }
}

struct TokenCount: Equatable {
    var input: Int64 = 0, output: Int64 = 0, cached: Int64 = 0, unsplit: Int64 = 0
    var total: Int64 { input + output + unsplit }
    static func + (l: Self, r: Self) -> Self {
        .init(input: l.input + r.input, output: l.output + r.output,
              cached: l.cached + r.cached, unsplit: l.unsplit + r.unsplit)
    }
}
struct TokenDay {
    let day: Int // YYYYMMDD, local Gregorian calendar
    let tool: TokenTool
    let count: TokenCount
}

enum LedgerIssue: Error { case storage, source }
private let sqliteCopy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
private func digest(_ s: String) -> String {
    Data(SHA256.hash(data: Data(s.utf8))).base64EncodedString()
}
private func bindText(_ st: OpaquePointer, _ index: Int32, _ value: String) {
    _ = value.withCString { sqlite3_bind_text(st, index, $0, -1, sqliteCopy) }
}

// Only one scan runs at a time. Never persist paths, prompts, model responses or account data.
final class TokenLedger {
    private let db: OpaquePointer
    private var insert: OpaquePointer?
    private var failedWrite = false
    private var stamps = [String: String]()
    private var changed = [String: String]()
    init(file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var connection: OpaquePointer?
        guard sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let connection else { sqlite3_close(connection); throw LedgerIssue.storage }
        db = connection
        sqlite3_busy_timeout(db, 3000)
        try run("""
            PRAGMA journal_mode=WAL;
            PRAGMA synchronous=NORMAL;
            CREATE TABLE IF NOT EXISTS events (
               provider TEXT NOT NULL, keyhash TEXT NOT NULL, at INTEGER NOT NULL,
               inp INTEGER NOT NULL, outp INTEGER NOT NULL, cache INTEGER NOT NULL, extra INTEGER NOT NULL,
               PRIMARY KEY(provider,keyhash)
            ) WITHOUT ROWID;
            CREATE TABLE IF NOT EXISTS stamps (keyhash TEXT PRIMARY KEY, stamp TEXT NOT NULL);
            """)
        let st = try prepare("SELECT keyhash,stamp FROM stamps")
        defer { sqlite3_finalize(st) }
        while sqlite3_step(st) == SQLITE_ROW {
            stamps[String(cString: sqlite3_column_text(st,0))] = String(cString: sqlite3_column_text(st,1))
        }
        insert = try prepare("""
            INSERT INTO events VALUES(?,?,?,?,?,?,?)
            ON CONFLICT(provider,keyhash) DO UPDATE SET at=excluded.at, inp=excluded.inp,
             outp=excluded.outp, cache=excluded.cache, extra=excluded.extra
            WHERE excluded.inp + excluded.outp + excluded.extra > events.inp + events.outp + events.extra
            """)
    }
    deinit { sqlite3_finalize(insert); sqlite3_close(db) }
    private func prepare(_ sql: String) throws -> OpaquePointer {
        var s: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK, let s else { throw LedgerIssue.storage }
        return s
    }
    private func run(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw LedgerIssue.storage }
    }
    func record(_ tool: TokenTool, _ key: String, _ date: Date, _ input: Int64, _ output: Int64, _ cache: Int64) {
        guard !failedWrite, let st = insert, !key.isEmpty, input >= -1, output >= 0,
              input < 1_000_000_000_000, output < 1_000_000_000_000, input > 0 || output > 0,
              date.timeIntervalSince1970 >= 1_577_836_800, date.timeIntervalSince1970 < 4_102_444_800 else { return }
        sqlite3_reset(st)
        bindText(st,1,tool.rawValue); bindText(st,2,digest(key))
        sqlite3_bind_int64(st,3,Int64(date.timeIntervalSince1970))
        sqlite3_bind_int64(st,4,max(0,input))
        sqlite3_bind_int64(st,5,input < 0 ? 0 : output)
        sqlite3_bind_int64(st,6,max(0,min(input,cache)))
        sqlite3_bind_int64(st,7,input < 0 ? output : 0)
        if sqlite3_step(st) != SQLITE_DONE { failedWrite = true }
    }
    func unchanged(_ url: URL, stamp: String) -> Bool { stamps[digest(url.path)] == stamp }
    func mark(_ url: URL, stamp: String) { changed[digest(url.path)] = stamp }
    // Valid records from a partially readable provider survive. Failed files are retried.
    func ingest(_ tool: TokenTool, _ block: (TokenEmit) throws -> Void) throws -> Bool {
        changed.removeAll(keepingCapacity: true); failedWrite = false
        try run("BEGIN IMMEDIATE")
        TokenLines.active = self
        var complete = true, committed = false
        defer {
            TokenLines.active = nil; TokenLines.pending.removeAll(keepingCapacity: true)
            if !committed { try? run("ROLLBACK") }
        }
        do { try block { self.record(tool, $0, $1, $2, $3, $4) } } catch { complete = false }
        guard !failedWrite else { throw LedgerIssue.storage }
        let stmt = try prepare("INSERT OR REPLACE INTO stamps VALUES(?,?)")
        defer { sqlite3_finalize(stmt) }
        for (key,value) in changed {
            sqlite3_reset(stmt); bindText(stmt,1,key); bindText(stmt,2,value)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw LedgerIssue.storage }
        }
        try run("COMMIT"); committed = true
        for (key,value) in changed { stamps[key] = value }
        return complete
    }
    func days() throws -> [TokenDay] {
        // SQLite 'localtime' touches the timezone files on every row on macOS. Offset each
        // timestamp once in memory, then convert only distinct civil days to YYYYMMDD.
        let st = try prepare("SELECT provider,at,inp,outp,cache,extra FROM events")
        defer { sqlite3_finalize(st) }
        let zone = TimeZone.current
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(secondsFromGMT: 0)!
        var map: [Int:[TokenTool:TokenCount]] = [:]
        while true {
            let code = sqlite3_step(st)
            if code == SQLITE_DONE { break }
            guard code == SQLITE_ROW else { throw LedgerIssue.storage }
            guard let tool = TokenTool(rawValue: String(cString: sqlite3_column_text(st,0))) else { continue }
            let t = Int(sqlite3_column_int64(st,1))
            let day = (t + zone.secondsFromGMT(for:Date(timeIntervalSince1970:Double(t)))) / 86400
            let n = TokenCount(input:sqlite3_column_int64(st,2),output:sqlite3_column_int64(st,3),
                               cached:sqlite3_column_int64(st,4),unsplit:sqlite3_column_int64(st,5))
            map[day,default:[:]][tool] = (map[day]?[tool] ?? TokenCount()) + n
        }
        var result: [TokenDay] = []
        for day in map.keys.sorted() {
            let d = gregorian.dateComponents([.year,.month,.day],from:Date(timeIntervalSince1970:Double(day*86400)))
            let key = d.year! * 10000 + d.month! * 100 + d.day!
            for (tool,count) in map[day]! { result.append(TokenDay(day:key,tool:tool,count:count)) }
        }
        return result
    }
}

enum TokenLines {
    // Used only within a serialized background import.
    static weak var active: TokenLedger?
    static var pending = [URL: String]()
    static func stamp(_ url: URL) -> String? {
        func signature(_ path: String) -> String? {
            var s = stat()
            guard lstat(path,&s) == 0, (s.st_mode & S_IFMT) == S_IFREG else { return nil }
            return "\(s.st_ino)/\(s.st_size)/\(s.st_mtimespec.tv_sec)/\(s.st_mtimespec.tv_nsec)"
        }
        guard let main = signature(url.path) else { return nil }
        return url.pathExtension == "db" ? main + ":" + (signature(url.path + "-wal") ?? "") : main
    }
    static func unchanged(_ url: URL) -> Bool {
        guard let stamp = stamp(url) else { return false }
        if active?.unchanged(url,stamp:stamp) == true { return true }
        pending[url] = stamp
        return false
    }
    static func markScanned(_ url: URL) {
        if let before = pending.removeValue(forKey:url), before == stamp(url) { active?.mark(url,stamp:before) }
    }
    static func each(_ url: URL, containing: String, consume: (Data) -> Void) throws {
        guard !unchanged(url) else { return }
        let status = hx_read_counts(url.path, url.pathExtension == "zst" ? 1 : 0, containing) { p,n in
            guard let p else { return }
            autoreleasepool { consume(Data(bytes:p,count:n)) }
        }
        guard status == 0 else { throw LedgerIssue.source }
        markScanned(url)
    }
}
