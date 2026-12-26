import Foundation
import CryptoKit

/// GitHub Copilot 客户端的逐次计量。会话快照、检查点和关机汇总均为累计值，不能再加一次。
enum CopilotTokens {
    private struct Event: Decodable {
        struct Payload: Decodable {
            struct Usage: Decodable {
                struct Accounting: Decodable { let usageId: String? }
                let accounting: Accounting?
                let inputTokens, outputTokens: Int64
                let cacheReadTokens: Int64?
            }
            let usage: Usage
        }
        let type, timestamp: String
        let id: String?
        let data: Payload
    }

    static func scan(home: URL, emit: (String, Date, Int64, Int64, Int64) -> Void) throws {
        let root = home.appendingPathComponent(".copilot/session-state", isDirectory: true)
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return }
        let folders = try fm.contentsOfDirectory(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])
        let decoder = JSONDecoder()
        let precise = ISO8601DateFormatter(), plain = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var failure: Error?
        for folder in folders {
            do {
                let kind = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard kind.isDirectory == true, kind.isSymbolicLink != true else { continue }
                let file = folder.appendingPathComponent("events.jsonl")
                guard fm.fileExists(atPath: file.path),
                      try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { continue }
                try TokenLines.each(file, containing: "session.usage_record") { line in
                    guard let event = try? decoder.decode(Event.self, from: line),
                          event.type == "session.usage_record",
                          let time = precise.date(from: event.timestamp) ?? plain.date(from: event.timestamp)
                    else { return }
                    let usage = event.data.usage
                    guard let id = usage.accounting?.usageId ?? event.id, !id.isEmpty,
                          usage.inputTokens >= 0, usage.outputTokens >= 0,
                          usage.inputTokens > 0 || usage.outputTokens > 0,
                          usage.inputTokens <= Int64.max - usage.outputTokens else { return }
                    // 命中缓存和写缓存均已包含在 inputTokens，推理已包含在 outputTokens。
                    // 优先采用 usageId，使复制或分叉会话中的同一请求在账本里只计一次。
                    let key = Data(SHA256.hash(data: Data(id.utf8))).base64EncodedString()
                    let read = min(usage.inputTokens, max(0, usage.cacheReadTokens ?? 0))
                    emit(key, time, usage.inputTokens, usage.outputTokens, read)
                }
            } catch { failure = error }
        }
        if let failure { throw failure }
    }
}
