import SwiftUI

@MainActor final class TokenStore: ObservableObject {
    @Published private(set) var days: [TokenDay] = []
    @Published private(set) var loading: String?
    @Published private(set) var updated: Date?
    @Published private(set) var warnings: [String] = []
    @Published private(set) var storageError = false
    @Published private(set) var now = TokenPeriod.anchor()
    private static let worker = DispatchQueue(label:"cn.huixin.tokenmanager.usage",qos:.utility)
    private var timer: Timer?
    private let demo = CommandLine.arguments.contains("--demo")
    private var lastStart: Date?
    private var file: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("汇芯 Token 管家/token-usage-v1.sqlite")
    }
    func start() {
        guard timer == nil, !demo else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval:300,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }
    func refresh(force: Bool = false) {
        now = TokenPeriod.anchor()
        guard !demo, loading == nil, force || lastStart.map({ Date().timeIntervalSince($0) >= 60 }) ?? true else { return }
        lastStart = Date(); loading = "读取本地统计"; storageError = false
        let url = file, home = FileManager.default.homeDirectoryForCurrentUser
        Self.worker.async { [weak self] in
            do {
                let book = try TokenLedger(file:url)
                var issues = [String]()
                let initial = try book.days()
                DispatchQueue.main.async { [weak self] in self?.days = initial }
                let order: [TokenTool] = [.codebuddy,.openclaw,.opencode,.claude,.copilot,.codex,.workbuddy,.antigravity]
                for tool in order {
                    DispatchQueue.main.async { [weak self] in self?.loading = tool.title }
                    let complete = try book.ingest(tool) { emit in try LocalTokens.scan(tool,home:home,emit:emit) }
                    if !complete { issues.append(tool.title) }
                    if initial.isEmpty {
                        let rows = try book.days()
                        DispatchQueue.main.async { [weak self] in self?.days = rows }
                    }
                }
                let rows = try book.days(), failures = issues
                DispatchQueue.main.async { [weak self] in
                    self?.days = rows; self?.warnings = failures
                    self?.updated = Date(); self?.loading = nil
                }
            } catch {
                DispatchQueue.main.async { [weak self] in self?.storageError = true; self?.loading = nil }
            }
        }
    }
    #if DEBUG
    func loadPreview(_ rows: [TokenDay]) { days = rows; updated = Date() }
    #endif
}
