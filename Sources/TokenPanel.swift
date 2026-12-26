import SwiftUI
import AppKit
import UniformTypeIdentifiers

private func exact(_ n: Int64) -> String {
    n.formatted(.number.locale(Locale(identifier:"en_US")))
}
private func scaled(_ n: Int64) -> String {
    if n >= 100_000_000 { return String(format:"%.2f 亿",Double(n)/100_000_000) }
    if n >= 10_000 { return String(format:"%.2f 万",Double(n)/10_000) }
    return exact(n)
}
private extension TokenTool {
    var color: Color {
        switch self {
        case .codex: return Color(red:0.06, green:0.54, blue:0.43)
        case .antigravity: return Color(red:0.36, green:0.41, blue:0.88)
        case .workbuddy: return Color(red:0.84,green:0.23,blue:0.32)
        case .claude: return Color(red:0.84,green:0.44,blue:0.22)
        case .copilot: return .purple
        case .opencode: return .cyan
        case .codebuddy: return .blue
        case .openclaw: return .pink
        }
    }
    var symbol: String {
        switch self {
        case .codex: return "terminal"
        case .antigravity: return "sparkles"
        case .workbuddy: return "square.stack.3d.up"
        case .claude: return "sun.max"
        case .copilot: return "chevron.left.forwardslash.chevron.right"
        case .opencode: return "text.alignleft"
        case .codebuddy: return "curlybraces"
        case .openclaw: return "bolt"
        }
    }
}

struct TokenPanel: View {
    @ObservedObject var store: TokenStore
    @State private var period: TokenPeriod = .month
    @State private var history: Int?
    @State private var selection: TokenTool?
    @State private var hovered: TokenTool?
    @State private var barIndex: Int?
    @State private var exportFailed = false
    private var anchor: Int { history ?? store.now }
    private var current: Int { period.start(store.now) }
    private var first: Int { period.start(min(store.days.map(\.month).min() ?? store.now,store.now)) }
    private var report: TokenReport { TokenReport(days:store.days,period:period,anchor:anchor) }
    private let labelFont = Font.system(size:11,weight:.medium)

    var body: some View {
        let r = report
        VStack(alignment:.leading,spacing:12) {
            toolbar(r)
            HStack(spacing:12) {
                summary(r).frame(width:266,height:321)
                breakdown(r).frame(maxWidth:.infinity).frame(height:321)
            }
            HStack(spacing:6) {
                if store.storageError {
                    Label("统计库暂不可用，请点更新重试",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                } else if !store.warnings.isEmpty {
                    Text("部分记录未读全 · " + store.warnings.joined(separator:"、")).foregroundStyle(.orange)
                } else {
                    Text("仅统计本机有记录的请求，输入已含缓存。横线表示本期无记录。")
                }
                Spacer(minLength:4)
                if let name = store.loading {
                    ProgressView().controlSize(.mini)
                    Text("正在汇总 · " + name)
                } else if let date = store.updated {
                    Text("更新于 " + date.formatted(date:.omitted,time:.standard) + " · 每 5 分钟同步")
                }
            }.font(.system(size:10.5)).foregroundStyle(.secondary).lineLimit(1)
        }
        .onAppear { store.refresh() }
        .onChange(of: period) { old,new in
            if history != nil {
                let next = min(old.start(anchor) + old.rawValue - 1, store.now)
                history = new.start(next) == current ? nil : next
            }
            barIndex = nil
        }
        .alert("无法写入文件，请重新选择保存位置",isPresented:$exportFailed) { Button("好",role:.cancel) {} }
    }
    private func move(_ to: Int) {
        history = to >= current ? nil : to
        barIndex = nil
    }
    private func toolbar(_ r: TokenReport) -> some View {
        HStack(spacing:12) {
            Picker("统计周期",selection:$period) {
                ForEach(TokenPeriod.allCases) { p in Text(p.title).tag(p) }
            }.labelsHidden().pickerStyle(.segmented).frame(width:197)
            Spacer()
            Button { move(period.start(anchor) - period.rawValue) } label: {
                Image(systemName:"chevron.left").frame(width:22,height:22)
            }.disabled(period.start(anchor) <= first).buttonStyle(.plain).help("上一期")
            Menu {
                ForEach(Array(stride(from:current,through:first,by:-period.rawValue)),id:\.self) { t in
                    Button { move(t) } label: {
                        if t == period.start(anchor) { Label(period.title(t),systemImage:"checkmark") }
                        else { Text(period.title(t)) }
                    }
                }
            } label: {
                Text(r.title).font(.system(size:14,weight:.semibold)).frame(minWidth:125)
            }.menuStyle(.borderlessButton).fixedSize()
            Button { move(period.start(anchor) + period.rawValue) } label: {
                Image(systemName:"chevron.right").frame(width:22,height:22)
            }.disabled(period.start(anchor) >= current).buttonStyle(.plain).help("下一期")
            Button(period.current) { move(current) }.controlSize(.small).disabled(history == nil)
            Spacer()
            Button { export(r) } label: { Label("导出 CSV",systemImage:"square.and.arrow.up") }
                .controlSize(.small).disabled(r.total.total == 0 || store.loading != nil)
                .help("导出本期全部工具的精确用量及合计")
        }.frame(height:28)
    }

    private func summary(_ r: TokenReport) -> some View {
        let count = selection.map { r.byTool[$0] ?? TokenCount() } ?? r.total
        let series = r.series(selection)
        let color = selection?.color ?? accent
        let peak = max(1,series.map(\.1).max() ?? 0)
        return VStack(alignment:.leading,spacing:0) {
            HStack {
                Text(selection?.title ?? "Token 总消耗").font(.system(size:14,weight:.semibold))
                Spacer()
                if selection != nil {
                    Button("看总计") { selection = nil }.buttonStyle(.plain).foregroundStyle(.secondary).font(labelFont)
                } else { Text("\(r.byTool.count) 个工具有记录").font(.system(size:10)).foregroundStyle(.secondary) }
            }.frame(height:18)
            Text(count.total == 0 ? "—" : scaled(count.total))
                .font(.system(size:34,weight:.bold,design:.rounded)).monospacedDigit().lineLimit(1)
                .minimumScaleFactor(0.68).padding(.top,7)
            Text(count.total > 0 ? exact(count.total) + " Token" : (store.loading == nil ? "本期暂无记录" : "正在汇总历史记录"))
                .font(.system(size:11)).monospacedDigit().foregroundStyle(.secondary).textSelection(.enabled)
            Spacer(minLength:6)
            HStack {
                if let i = barIndex, series.indices.contains(i) {
                    Text(series[i].0 + " · " + exact(series[i].1)).monospacedDigit()
                } else {
                    Text(period == .month ? "每日用量" : "各月用量")
                    Spacer()
                    if count.total > 0 { Text("峰值 " + scaled(peak)).monospacedDigit() }
                }
            }.font(.system(size:10.5)).foregroundStyle(.secondary).frame(height:15)
            HStack(alignment:.bottom,spacing:period == .month ? 2 : 5) {
                ForEach(series.indices,id:\.self) { i in
                    let value = series[i].1
                    ZStack(alignment:.bottom) {
                        Rectangle().fill(.clear).frame(maxWidth:.infinity)
                        RoundedRectangle(cornerRadius:2)
                            .fill(value == 0 ? Color.secondary.opacity(0.14) : color.opacity(barIndex == i ? 1 : 0.77))
                            .frame(maxWidth:period == .quarter ? 34 : .infinity)
                            .frame(height:value == 0 ? 2 : max(3,58 * CGFloat(value)/CGFloat(peak)))
                    }.contentShape(Rectangle()).onHover { on in
                        if on { barIndex = i } else if barIndex == i { barIndex = nil }
                    }.accessibilityLabel(series[i].0 + " " + exact(value) + " Token")
                }
            }.frame(height:62).padding(.top,3)
            HStack {
                if period == .quarter {
                    ForEach(series.indices,id:\.self) { i in Text(series[i].0).frame(maxWidth:.infinity) }
                } else {
                    Text(series.first?.0 ?? ""); Spacer(); Text(series.last?.0 ?? "")
                }
            }.font(.system(size:9)).foregroundStyle(.secondary).padding(.top,3)
            Spacer(minLength:7)
            Divider()
            VStack(spacing:7) {
                metric("输入",count.input,count.total)
                metric("输出",count.output,count.total)
                metric("其中缓存命中",count.cached,count.total,muted:true)
            }.padding(.top,10)
        }.padding(16).frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:15))
    }
    private func metric(_ text: String, _ amount: Int64, _ total: Int64, muted: Bool = false) -> some View {
        HStack {
            Text(text).foregroundStyle(.secondary)
            Spacer()
            Text(total == 0 ? "—" : exact(amount)).monospacedDigit().foregroundStyle(muted ? .secondary : .primary)
        }.font(.system(size:11.5))
    }

    private func breakdown(_ r: TokenReport) -> some View {
        VStack(spacing:0) {
            HStack(spacing:0) {
                Text("工具").frame(maxWidth:.infinity,alignment:.leading)
                Text("输入").frame(width:103,alignment:.trailing)
                Text("输出").frame(width:90,alignment:.trailing)
                Text("合计 Token").frame(width:124,alignment:.trailing)
                Text("占比").frame(width:108,alignment:.trailing)
            }.font(labelFont).foregroundStyle(.secondary).padding(.horizontal,10).frame(height:28)
            Divider()
            ForEach(r.ranked) { tool in
                let value = r.byTool[tool]
                let fraction = Double(value?.total ?? 0) / Double(max(1,r.total.total))
                Button {
                    selection = selection == tool ? nil : tool
                    barIndex = nil
                } label: {
                    HStack(spacing:0) {
                        HStack(spacing:8) {
                            Image(systemName:tool.symbol).font(.system(size:12,weight:.medium))
                                .foregroundStyle(tool.color).frame(width:17)
                            Text(tool.title).font(.system(size:12,weight:.medium)).lineLimit(1)
                            if store.warnings.contains(tool.title) { Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange) }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        Text(value.map { scaled($0.input) } ?? "—").frame(width:103,alignment:.trailing).foregroundStyle(.secondary)
                        Text(value.map { scaled($0.output) } ?? "—").frame(width:90,alignment:.trailing).foregroundStyle(.secondary)
                        Text(value.map { exact($0.total) } ?? "—").fontWeight(.semibold).frame(width:124,alignment:.trailing)
                        HStack(spacing:5) {
                            ZStack(alignment:.leading) {
                                Capsule().fill(tool.color.opacity(0.11)).frame(width:44,height:5)
                                if fraction > 0 { Capsule().fill(tool.color).frame(width:max(2,44*fraction),height:5) }
                            }
                            Text(value == nil ? "—" : (fraction < 0.001 ? "<0.1%" : String(format:"%.1f%%",100*fraction)))
                                .font(.system(size:10.5)).frame(width:43,alignment:.trailing)
                        }.frame(width:108,alignment:.trailing)
                    }.font(.system(size:11.5)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.82)
                    .padding(.horizontal,10).frame(height:32.5).contentShape(Rectangle())
                    .background(tool.color.opacity(selection == tool ? 0.14 : hovered == tool ? 0.07 : 0),in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).onHover { over in
                    if over { hovered = tool } else if hovered == tool { hovered = nil }
                }.help(tool.source + "。点击查看该工具的趋势，再点一次返回总计。")
            }
        }.padding(.horizontal,10).frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:15))
    }
    private func export(_ r: TokenReport) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "汇芯 Token 消耗-" + r.title.replacingOccurrences(of:" ",with:"") + ".csv"
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps:true)
        if panel.runModal() == .OK, let file = panel.url {
            do { try r.csv.write(to:file,atomically:true,encoding:.utf8) } catch { exportFailed = true }
        }
    }
}
