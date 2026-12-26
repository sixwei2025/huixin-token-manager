import Foundation
import SQLite3

enum LocalTokens {
    private struct CodexEvent: Decodable {
        let type, timestamp: String
        let payload: Payload
        struct Payload: Decodable {
            let type: String
            let info: Info
        }
        struct Info: Decodable {
            let last_token_usage: Usage?
            let total_token_usage: Usage?
        }
        struct Usage: Decodable, Equatable {
            let input_tokens, output_tokens: Int64
            let total_tokens, cached_input_tokens: Int64?
        }
    }
    private struct Message: Decodable {
        let type, timestamp: String
        let id, requestId, uuid: String?
        let message: Response
        struct Response: Decodable {
            let role: String
            let id, model: String?
            let usage: Counts
        }
        struct Counts: Decodable {
            let input_tokens, output_tokens, cache_creation_input_tokens, cache_read_input_tokens: Int64?
            let input, output, cacheRead, cacheWrite: Int64?
        }
    }
    static func scan(_ tool: TokenTool, home: URL, emit: TokenEmit) throws {
        switch tool {
        case .antigravity: return try AntigravityTokens.scan(home:home,emit:emit)
        case .copilot: return try CopilotTokens.scan(home:home,emit:emit)
        case .workbuddy: return try WorkBuddyTokens.scan(home:home,emit:emit)
        case .codebuddy: return try WorkBuddyTokens.scanCodeBuddy(home:home,emit:emit)
        case .opencode: return try openCode(home:home,emit:emit)
        default: break
        }
        let roots = tool == .codex ? [".codex/sessions",".codex/archived_sessions"] :
                    tool == .claude ? [".claude/projects"] : [".openclaw/agents"]
        let decoder = JSONDecoder(), iso = ISO8601DateFormatter(), plain = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        func date(_ s: String) -> Date? { iso.date(from:s) ?? plain.date(from:s) }
        var failed = false
        for root in roots {
            let base = home.appendingPathComponent(root)
            guard FileManager.default.fileExists(atPath:base.path) else { continue }
            guard let files = FileManager.default.enumerator(at:base,includingPropertiesForKeys:nil,
                options:[.skipsHiddenFiles,.skipsPackageDescendants],
                errorHandler:{ _,_ in failed = true; return true }) else { failed = true; continue }
            for case let file as URL in files {
                let name = file.lastPathComponent
                guard name.hasSuffix(".jsonl") || (tool == .codex && name.hasSuffix(".jsonl.zst")) else { continue }
                if tool == .openclaw && file.deletingLastPathComponent().lastPathComponent != "sessions" { continue }
                do {
                    if tool == .codex {
                        var previous: CodexEvent.Usage?
                        try TokenLines.each(file,containing:"\"token_count\"") { line in
                            guard let row = try? decoder.decode(CodexEvent.self,from:line), row.type == "event_msg",
                                row.payload.type == "token_count" else { return }
                            let info = row.payload.info
                            let cumulative = info.total_token_usage
                            if let cumulative, previous == cumulative { return }
                            let prev = previous
                            previous = cumulative
                            guard let time = date(row.timestamp) else { return }
                            var i:Int64, o:Int64, c:Int64
                            if let u = info.last_token_usage {
                                i = u.input_tokens; o = u.output_tokens; c = u.cached_input_tokens ?? 0
                            } else if let u = cumulative, let prev,
                                u.input_tokens >= prev.input_tokens, u.output_tokens >= prev.output_tokens,
                                prev.input_tokens >= 0, prev.output_tokens >= 0 {
                                i = u.input_tokens - prev.input_tokens; o = u.output_tokens - prev.output_tokens
                                c = max(0,u.cached_input_tokens ?? 0) - max(0,prev.cached_input_tokens ?? 0)
                            } else { return }
                            guard i >= 0, o >= 0 else { return }
                            // Do not sum cumulative snapshots, or count replayed events again on archive/fork.
                            emit("\(row.timestamp)/\(i)/\(o)/\(c)/\(cumulative?.total_tokens ?? -1)",time,i,o,c)
                        }
                    } else {
                        try TokenLines.each(file,containing:"\"usage\"") { data in
                            guard let obj = try? decoder.decode(Message.self,from:data),
                                obj.message.role == "assistant", obj.message.model != "<synthetic>",
                                let at = date(obj.timestamp) else { return }
                            let usage = obj.message.usage
                            let isClaude = tool == .claude
                            let read = (isClaude ? usage.cache_read_input_tokens : usage.cacheRead) ?? 0
                            let write = (isClaude ? usage.cache_creation_input_tokens : usage.cacheWrite) ?? 0
                            guard let input = isClaude ? usage.input_tokens : usage.input,
                                  let output = isClaude ? usage.output_tokens : usage.output,
                                  [read,write,input,output].allSatisfy({ (0...1_000_000_000_000).contains($0) }) else { return }
                            if isClaude, obj.type == "assistant", let id = obj.message.id ?? obj.requestId ?? obj.uuid {
                                emit(id,at,input+read+write,output,read)
                            } else if !isClaude, obj.type == "message", let id = obj.id {
                                emit(id + "|" + obj.timestamp,at,input+read+write,output,read)
                            }
                        }
                    }
                } catch { failed = true }
            }
        }
        if failed { throw LedgerIssue.source }
    }

    private static func openCode(home: URL, emit: TokenEmit) throws {
        let file = home.appendingPathComponent(".local/share/opencode/opencode.db")
        let fm = FileManager.default
        guard fm.fileExists(atPath:file.path), !TokenLines.unchanged(file) else { return }
        guard try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]).isRegularFile == true,
              !fm.fileExists(atPath:file.path+"-journal") else { throw LedgerIssue.source }
        let wal = fm.fileExists(atPath:file.path+"-wal")
        if wal && !fm.fileExists(atPath:file.path+"-shm") { throw LedgerIssue.source }
        let uri = file.absoluteString + (wal ? "?mode=ro" : "?mode=ro&immutable=1")
        var ptr: OpaquePointer?
        defer { sqlite3_close(ptr) }
        guard sqlite3_open_v2(uri,&ptr,SQLITE_OPEN_READONLY | SQLITE_OPEN_URI,nil) == SQLITE_OK,
              let db = ptr else { throw LedgerIssue.source }
        sqlite3_busy_timeout(db,150)
        sqlite3_exec(db,"PRAGMA trusted_schema=OFF",nil,nil,nil)
        let fields = ["input","output","reasoning","cache.read","cache.write"]
            .map { "json_extract(data,'$.tokens." + $0 + "')" }.joined(separator:",")
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        for (table,predicate) in [("session_message","type='assistant'"),("message","json_extract(data,'$.role')='assistant'")] {
            let q = "SELECT id,time_created," + fields + " FROM " + table + " WHERE json_valid(data) AND " + predicate
            if sqlite3_prepare_v2(db,q,-1,&statement,nil) == SQLITE_OK { break }
        }
        guard let st = statement else { throw LedgerIssue.source }
        while true {
            let result = sqlite3_step(st)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw LedgerIssue.source }
            guard let id = sqlite3_column_text(st,0) else { continue }
            let at = Date(timeIntervalSince1970:sqlite3_column_double(st,1)/1000)
            let x = (2...6).map { sqlite3_column_int64(st,Int32($0)) }
            guard x.allSatisfy({ (0...1_000_000_000_000).contains($0) }) else { continue }
            emit(String(cString:id),at,x[0]+x[3]+x[4],x[1]+x[2],x[3])
        }
        TokenLines.markScanned(file)
    }
}
