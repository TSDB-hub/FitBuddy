import Foundation

// ============================================================
//  TrendData — 日/周/月/年 四档聚合（体重、饮水、饮食共用一份）
//  用法：TrendData(anchor:granularity:value:) 得到 values/labels/range
// ============================================================

enum TrendGranularity: Int, CaseIterable {
    case day = 0, week, month, year

    static let titles = ["日", "周", "月", "年"]

    var headLabel: String {
        switch self {
        case .day: return "今日"
        case .year: return "日均"
        default: return "平均"
        }
    }
}

struct TrendData {
    let values: [Double]
    let labels: [String]
    let rangeText: String
    let headValue: Double?

    /// - anchor: 所选日期
    /// - granularity: 粒度
    /// - value: 某天的值，返回 nil 表示当天无数据
    init(anchor: Date,
         granularity: TrendGranularity,
         value: (Date) -> Double?) {
        let cal = DayKey.calendar
        let days = TrendData.periodDays(anchor: anchor, granularity: granularity)

        switch granularity {
        case .day, .week, .month:
            // 空值记 0，但平均只统计有数据的点
            values = days.map { value($0) ?? 0 }
            labels = TrendData.dayLabels(days, granularity: granularity)
            if let f = days.first, let l = days.last {
                rangeText = granularity == .day ? Fmt.fullDate(f) : "\(Fmt.date(f)) – \(Fmt.date(l))"
            } else {
                rangeText = ""
            }

        case .year:
            // 以 anchor 为最后一天：只统计到当前月份，不显示未来的月份
            let monthCount = cal.component(.month, from: anchor)
            values = (0..<monthCount).map { m in
                guard let start = cal.date(byAdding: .month, value: m, to: DayKey.startOfYear(anchor)),
                      let n = cal.range(of: .day, in: .month, for: start)?.count else { return 0 }
                let collect = (0..<n).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
                    .compactMap { value($0) }
                return collect.isEmpty ? 0 : collect.reduce(0, +) / Double(collect.count)
            }
            labels = (1...monthCount).map { "\($0)月" }
            let first = DayKey.startOfYear(anchor)
            rangeText = "\(Fmt.date(first)) – \(Fmt.date(anchor))"
        }

        let nonZero = values.filter { $0 > 0 }
        if granularity == .day {
            headValue = values.first.flatMap { $0 > 0 ? $0 : nil }
        } else {
            headValue = nonZero.isEmpty ? nil : nonZero.reduce(0, +) / Double(nonZero.count)
        }
    }

    /// 直接给定柱子和标签（日视图按餐次拆分时用）
    init(values: [Double], labels: [String], rangeText: String) {
        self.values = values
        self.labels = labels
        self.rangeText = rangeText
        let nz = values.filter { $0 > 0 }
        self.headValue = nz.isEmpty ? nil : nz.reduce(0, +) / Double(nz.count)
    }

    /// 四档覆盖的日期
    private static func periodDays(anchor: Date, granularity: TrendGranularity) -> [Date] {
        let cal = DayKey.calendar
        switch granularity {
        case .day:
            return [DayKey.normalize(anchor)]
        case .week:
            // 以 anchor 为最后一天的近 7 天（前 6 天 + 当天）
            return (0..<7).compactMap { cal.date(byAdding: .day, value: $0 - 6, to: anchor) }
        case .month:
            // 以 anchor 为最后一天：只统计到当天
            let start = DayKey.startOfMonth(anchor)
            let n = cal.component(.day, from: anchor)
            return (0..<n).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        case .year:
            return []
        }
    }

    private static func dayLabels(_ days: [Date], granularity: TrendGranularity) -> [String] {
        let cal = DayKey.calendar
        switch granularity {
        case .day:
            return ["今天"]
        case .week:
            let symbols = ["日", "一", "二", "三", "四", "五", "六"]
            return days.map { d in
                let w = cal.component(.weekday, from: d) - 1
                return symbols[max(0, min(6, w))]
            }
        case .month:
            return days.map { d in
                let day = cal.component(.day, from: d)
                return (day == 1 || day % 7 == 0) ? "\(day)" : ""
            }
        case .year:
            return (1...12).map { "\($0)月" }
        }
    }
}