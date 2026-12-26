import Foundation
import SQLite3

/// 全部来源均在独立的临时目录内合成，不使用真实账号、会话或已有账本。
@main
struct TokenLedgerTests {
    struct Failure: Error, CustomStringConvertible { let description: String }
    static func check(_ value: Bool, _ note: String, line: Int = #line) throws {
        if !value { throw Failure(description: "TokenLedgerTests:\(line) \(note)") }
    }

    static func put(_ url: URL, _ data: Data) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
    static func db(_ url: URL, _ sql: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        try check(sqlite3_open(url.path, &handle) == SQLITE_OK, "创建测试数据库失败")
        try check(sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK, "测试数据写入失败")
    }

    // 一个原始块的合法 Zstandard 帧，测试归档读取，无需另装命令行工具。
    static func frame(_ s: String) -> Data {
        let bytes = Data(s.utf8)
        precondition(bytes.count < 128 * 1024)
        var frame = Data([0x28, 0xb5, 0x2f, 0xfd, 0xa0])
        for i in 0..<4 { frame.append(UInt8(truncatingIfNeeded: bytes.count >> (8*i))) }
        for i in 0..<3 { frame.append(UInt8(truncatingIfNeeded: ((bytes.count << 3) | 1) >> (8*i))) }
        frame.append(bytes)
        return frame
    }

    @discardableResult
    static func refresh(_ ledger: TokenLedger, _ home: URL, _ tool: TokenTool,
                        complete: Bool = true) throws -> Int {
        var sent = 0
        let ok = try ledger.ingest(tool) { emit in
            try LocalTokens.scan(tool, home: home) { id, date, input, output, cache in
                sent += 1
                emit(id, date, input, output, cache)
            }
        }
        try check(ok == complete, "\(tool) 扫描状态有误")
        return sent
    }
    static func count(_ ledger: TokenLedger, _ tool: TokenTool,
                      _ input: Int64, _ output: Int64, _ cache: Int64, extra: Int64 = 0) throws {
        let actual = try ledger.days().filter { $0.tool == tool }.reduce(TokenCount()) { $0 + $1.count }
        try check(actual == TokenCount(input: input, output: output, cached: cache, unsplit: extra)
                  && actual.total == input + output + extra, "\(tool) 用量有误 \(actual)")
    }

    static func main() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("hx-token-test-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let file = home.appendingPathComponent("test.sqlite")
        func path(_ s: String) -> URL { home.appendingPathComponent(s) }
        func lines(_ name: String, _ rows: [String]) throws {
            try put(path(name), Data(rows.joined(separator: "\n").utf8))
        }
        let live = ".codex/sessions/2026/03/31/a.jsonl"
        let archive = path(".codex/archived_sessions/a.jsonl.zst")
        let first = #"{"timestamp":"2026-03-31T15:59:59.200Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":100,"output_tokens":9,"cached_input_tokens":80,"reasoning_output_tokens":6},"total_token_usage":{"input_tokens":100,"output_tokens":9,"cached_input_tokens":80,"total_tokens":109}}}}"#
        let replay = first.replacingOccurrences(of: "59.200", with: "59.800")
        let second = #"{"timestamp":"2026-03-31T16:00:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":150,"output_tokens":14,"cached_input_tokens":110,"total_tokens":164}}}}"#
        let third = #"{"timestamp":"2027-01-01T12:00:00Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":26,"output_tokens":7,"cached_input_tokens":9}}}}"#
        try lines(live, [String(repeating: "x", count: 262_086), first, replay, second])
        try put(archive, frame(first + "\n" + replay + "\n" + second + "\n" + third))

        let claude = #"{"type":"assistant","timestamp":"2026-01-01T00:00:00+08:00","message":{"role":"assistant","id":"m1","usage":{"input_tokens":7,"cache_creation_input_tokens":5,"cache_read_input_tokens":8,"output_tokens":1}}}"#
        let finished = claude.replacingOccurrences(of: "tokens\":1", with: "tokens\":16")
        try lines(".claude/projects/project/a.jsonl", [claude, finished, claude,
            claude.replacingOccurrences(of: #""id":"m1""#, with: #""id":"m2","model":"<synthetic>""#),
            #"{"type":"assistant","timestamp":"bad","message":{"usage":null}}"#])
        let wb = #"{"type":"function_call","timestamp":1774972799000,"providerData":{"messageId":"q1","usage":{"inputTokens":34,"outputTokens":5,"totalTokens":39},"rawUsage":{"prompt_cache_hit_tokens":23}}}"#
        try lines(".workbuddy/projects/a/main.jsonl", [wb, wb.replacingOccurrences(of: ":39", with: ":999").replacingOccurrences(of:"q1",with:"bad")])
        try lines(".workbuddy/projects/a/subagents/sub.jsonl", [wb, wb.replacingOccurrences(of: "99000", with: "99001")])
        try lines(".codebuddy/projects/b/entry.jsonl", [wb])
        let copilot = #"{"type":"session.usage_record","id":"e1","timestamp":"2026-03-31T16:00:00.002Z","data":{"usage":{"accounting":{"usageId":"usage-1"},"inputTokens":70,"cacheReadTokens":61,"cacheWriteTokens":6,"outputTokens":8,"reasoningTokens":2}}}"#
        try lines(".copilot/session-state/s/events.jsonl", [copilot,
            copilot.replacingOccurrences(of:"e1",with:"e2"),
            copilot.replacingOccurrences(of:"usage_record",with:"usage_checkpoint").replacingOccurrences(of:"usage-1",with:"skip"), #"{"type":"session.usage_record""#])
        let claw = #"{"type":"message","timestamp":"2026-04-01T01:00:00+08:00","id":"oc-1","message":{"role":"assistant","usage":{"input":3,"cacheRead":9,"cacheWrite":4,"output":8}}}"#
        try lines(".openclaw/agents/a/sessions/one.jsonl", [claw, claw])
        try db(path(".local/share/opencode/opencode.db"), """
            CREATE TABLE message(id TEXT, time_created INTEGER, data TEXT);
            INSERT INTO message VALUES('x',1774972799000,'{"role":"assistant","tokens":{"input":3,"output":4,"reasoning":5,"cache":{"read":6,"write":7}}}');
            INSERT INTO message VALUES('y',1774972799000,'{"role":"user","tokens":{"input":100}}');
            """)
        // 合成生成元数据，输入 11、缓存 12、推理 2、输出 5，时间戳 1774972799。
        try db(path(".gemini/antigravity/conversations/q.db"), """
            CREATE TABLE gen_metadata(idx INTEGER, data BLOB);
            INSERT INTO gen_metadata VALUES(4, X'0a142208100b280c480250054a08220608ffdeafce06');
            """)
        do {
            let ledger = try TokenLedger(file:file)
            for tool in TokenTool.allCases { try refresh(ledger, home, tool) }
            try count(ledger, .codex, 176, 21, 119)
            try count(ledger, .claude, 20, 16, 8)
            try count(ledger, .workbuddy, 68, 10, 46)
            try count(ledger, .codebuddy, 34, 5, 23)
            try count(ledger, .copilot, 70, 8, 61)
            try count(ledger, .openclaw, 16, 8, 9)
            try count(ledger, .opencode, 16, 9, 6)
            try count(ledger, .antigravity, 23, 7, 12)
            let groups = try ledger.days().filter { $0.tool == .codex }
            let local = Calendar(identifier:.gregorian)
            var expected: [Int:Int64] = [:]
            for (ts, value) in [(1774972799,109), (1774972800,55), (1798804800,33)] {
                let date = Date(timeIntervalSince1970:Double(ts))
                let d = local.component(.year,from:date)*10000 + local.component(.month,from:date)*100 + local.component(.day,from:date)
                expected[d,default:0] += Int64(value)
            }
            try check(Dictionary(uniqueKeysWithValues: groups.map { ($0.day,$0.count.total) }) == expected,
                      "跨日、跨季度或跨年时未按当地日期入账")
            let grand = try ledger.days().reduce(Int64(0)) { $0 + $1.count.total }
            try check(grand == 507, "合计与分工具不一致")
            for tool in TokenTool.allCases {
                try check(try refresh(ledger, home, tool) == 0, "\(tool) 未跳过未变更文件")
            }
        }

        let ledger = try TokenLedger(file:file)
        try check(try refresh(ledger, home, .codex) == 0, "重新打开账本后文件签名丢失")
        try lines(live, [first, replay, second, third, third.replacingOccurrences(of:"12:00:00",with:"12:01:00")])
        try refresh(ledger, home, .codex)
        try count(ledger, .codex, 202, 28, 128)
        let broken = path(".codex/archived_sessions/b.jsonl.zst")
        try put(broken, Data([0x28, 0xb5, 0x2f, 0xfd, 0]))
        try refresh(ledger, home, .codex, complete:false)
        try refresh(ledger, home, .codex, complete:false)
        try put(broken, frame(third))
        try refresh(ledger, home, .codex)
        try count(ledger, .codex, 202, 28, 128)
        let time = Date(timeIntervalSince1970:1774972799)
        let ok = try ledger.ingest(.copilot) { emit in
            emit("incomplete",time,-1,41,88)
            emit("incomplete",time,-1,13,88)
            emit("bad",time,-2,12,0)
            emit("zero",time,0,0,0)
            throw LedgerIssue.source
        }
        try check(!ok, "应标明来源不完整")
        try count(ledger, .copilot, 70, 8, 61, extra:41)
        let synthetic: [TokenDay] = [
            .init(day:20251231,tool:.codex,count:.init(input:800)),
            .init(day:20260101,tool:.codex,count:.init(input:100,output:20,cached:75)),
            .init(day:20260331,tool:.workbuddy,count:.init(input:180,output:10)),
            .init(day:20260401,tool:.codex,count:.init(input:5,output:5)),
            .init(day:20261231,tool:.antigravity,count:.init(input:15,output:5)),
            .init(day:20270101,tool:.codex,count:.init(input:900))
        ]
        for (period,expected) in [(TokenPeriod.month,Int64(120)),(.quarter,310),(.year,340)] {
            let report = TokenReport(days:synthetic,period:period,anchor:2026*12)
            try check(report.total.total == expected && report.total.cached == 75,"月季年合计错误")
            try check(report.series(nil).reduce(Int64(0)) { $0 + $1.1 } == expected,"图表和合计不一致")
            try check(report.series(.codex).reduce(Int64(0)) { $0 + $1.1 } == report.byTool[.codex]?.total,"工具图表错误")
            try check(report.csv.contains(",合计,") && report.csv.contains(",\(expected),75"),"导出合计错误")
        }
        try check(TokenReport(days:[],period:.month,anchor:2024*12+1).series(nil).count == 29,"闰年天数不正确")
        try check(TokenReport(days:synthetic,period:.quarter,anchor:2026*12+11).total.total == 20,"第四季度错误")
        try check(TokenReport(days:synthetic,period:.month,anchor:2026*12+9).byTool.isEmpty,"无记录月份应为空")
        print("PASS: TokenLedger · 8 项来源、缓存与推理、分段去重、归档、增量、跨期、重启、受损记录重试")
    }
}
