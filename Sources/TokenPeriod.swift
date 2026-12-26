import Foundation

enum TokenPeriod: Int, CaseIterable, Identifiable {
    case month = 1, quarter = 3, year = 12
    var id: Int { rawValue }
    var title: String { self == .month ? "月度" : self == .quarter ? "季度" : "年度" }
    var current: String { self == .month ? "本月" : self == .quarter ? "本季" : "今年" }
    func start(_ anchor: Int) -> Int { (anchor / rawValue) * rawValue }
    static func anchor(_ date: Date = Date()) -> Int {
        let c = Calendar(identifier:.gregorian).dateComponents([.year,.month],from:date)
        return (c.year ?? 2000) * 12 + (c.month ?? 1) - 1
    }
    func title(_ anchor: Int) -> String {
        let y = anchor / 12, m = anchor % 12 + 1
        switch self {
        case .month: return "\(y) 年 \(m) 月"
        case .quarter: return "\(y) 年 第 \((m-1)/3+1) 季度"
        case .year: return "\(y) 年"
        }
    }
    func monthRange(_ anchor: Int) -> Range<Int> { start(anchor)..<(start(anchor)+rawValue) }
}
extension TokenDay {
    var month: Int { (day/10000)*12 + (day/100)%100 - 1 }
}
struct TokenReport {
    let period: TokenPeriod, anchor: Int
    let days: [TokenDay]
    let byTool: [TokenTool:TokenCount]
    let total: TokenCount
    var title: String { period.title(anchor) }
    var ranked: [TokenTool] {
        TokenTool.allCases.sorted {
            let a = byTool[$0]?.total ?? 0, b = byTool[$1]?.total ?? 0
            return a == b ? $0.rawValue < $1.rawValue : a > b
        }
    }
    init(days: [TokenDay], period: TokenPeriod, anchor: Int) {
        self.period = period; self.anchor = anchor
        let range = period.monthRange(anchor)
        self.days = days.filter { range.contains($0.month) }
        var counts = [TokenTool: TokenCount]()
        for day in self.days { counts[day.tool] = counts[day.tool, default:.init()] + day.count }
        byTool = counts
        total = counts.values.reduce(TokenCount(),+)
    }
    func series(_ tool: TokenTool?) -> [(String, Int64)] {
        let entries = days.filter { tool == nil || $0.tool == tool }
        if period == .month {
            let calendar = Calendar(identifier:.gregorian)
            let date = calendar.date(from:DateComponents(year:anchor/12,month:anchor%12+1,day:1))!
            let range = calendar.range(of:.day,in:.month,for:date)!
            return range.map { d in ("\(d) 日",entries.filter { $0.day%100 == d }.reduce(0) { $0+$1.count.total }) }
        }
        return period.monthRange(anchor).map { m in
            ("\(m%12+1) 月",entries.filter { $0.month == m }.reduce(0) { $0+$1.count.total })
        }
    }
    var csv: String {
        let header = "统计周期,工具,输入（含缓存）,输出,未拆分,Token 合计,已记录的缓存读取（输入子集）"
        func line(_ label: String, _ n: TokenCount?) -> String {
            guard let n else { return "\(title),\(label),,,,," }
            return "\(title),\(label),\(n.input),\(n.output),\(n.unsplit),\(n.total),\(n.cached)"
        }
        return "\u{feff}" + ([header]+ranked.map { line($0.title,byTool[$0]) } + [line("合计",total)]).joined(separator:"\r\n") + "\r\n"
    }
}
