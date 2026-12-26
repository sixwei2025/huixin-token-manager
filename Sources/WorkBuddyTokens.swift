import Foundation

/// WorkBuddy 与 CodeBuddy 的本机请求记录格式一致。只解码用量元数据，
/// 不读取消息正文或工具参数，不用积分或上下文窗口占用量推算 Token。
enum WorkBuddyTokens {
    typealias Emit = (String, Date, Int64, Int64, Int64) -> Void

    static func scan(home: URL, emit: Emit) throws {
        try scanProjectLogs(home.appendingPathComponent(".workbuddy/projects"), emit: emit)
    }

    static func scanCodeBuddy(home: URL, emit: Emit) throws {
        try scanProjectLogs(home.appendingPathComponent(".codebuddy/projects"), emit: emit)
    }

    private struct Record: Decodable {
        let id: String?
        let timestamp: Int64
        let type: String
        let providerData: Provider
        let message: Message?
        struct Provider: Decodable {
            let messageId: String?
            let usage: Usage
            let rawUsage: Raw?
        }
        struct Usage: Decodable {
            let inputTokens, outputTokens: Int64
            let totalTokens: Int64?
        }
        struct Raw: Decodable {
            let prompt_cache_hit_tokens: Int64?
            let prompt_tokens_details: Details?
            struct Details: Decodable { let cached_tokens: Int64? }
        }
        struct Message: Decodable {
            let usage: Details?
            struct Details: Decodable { let cache_read_input_tokens: Int64? }
        }
    }

    private static func scanProjectLogs(_ dir: URL, emit: Emit) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path) else { return }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey]
        var readError: Error?
        guard let files = fm.enumerator(at: dir, includingPropertiesForKeys: keys,
                                        options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                        errorHandler: { _, error in readError = error; return true })
        else { throw CocoaError(.fileReadUnknown) }
        let decoder = JSONDecoder()
        for case let url as URL in files where url.pathExtension == "jsonl" {
            // 主会话和 subagents 下的子会话都按实际请求计入。
            do {
                let info = try url.resourceValues(forKeys: Set(keys))
                guard info.isRegularFile == true, info.isSymbolicLink != true else { continue }
                try TokenLines.each(url, containing: "\"usage\"") { data in
                    guard let row = try? decoder.decode(Record.self, from: data),
                          row.type == "function_call" || row.type == "message" || row.type == "model-usage",
                          let messageID = row.providerData.messageId ?? row.id, !messageID.isEmpty,
                          row.timestamp > 0 else { return }
                    // rawUsage、usage、message.usage 是同一次响应的不同表示。标准化输入
                    // 已包含缓存，输出已包含思考，不叠加原始统计或子模型的明细。
                    let usage = row.providerData.usage
                    let input = usage.inputTokens, output = usage.outputTokens
                    guard input >= 0, output >= 0, input <= Int64.max - output, input + output > 0,
                          usage.totalTokens == nil || usage.totalTokens == input + output else { return }
                    let cache = row.message?.usage?.cache_read_input_tokens
                        ?? row.providerData.rawUsage?.prompt_cache_hit_tokens
                        ?? row.providerData.rawUsage?.prompt_tokens_details?.cached_tokens ?? 0
                    let date = Date(timeIntervalSince1970: Double(row.timestamp) / 1000)
                    // 老版本重用 messageId，需带毫秒时间。相同请求被复制到另一文件时仍可去重。
                    emit("\(messageID):\(row.timestamp)", date, input, output, (0...input).contains(cache) ? cache : 0)
                }
            } catch { readError = error }
        }
        if let readError { throw readError }
    }
}
