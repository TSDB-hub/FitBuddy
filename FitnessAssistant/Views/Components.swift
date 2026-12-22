import SwiftUI
import Charts

// ============================================================
//  组件库 — 健康 App 风格
// ============================================================

// MARK: - 数字输入框

/// 数字输入：接受小数点、全角「。」与全角数字；0 显示为空
struct NumberTextField: View {
    @Binding var value: Double
    var placeholder: String = "0"
    var keyboard: UIKeyboardType = .decimalPad
    var alignment: TextAlignment = .trailing
    var font: Font = .system(size: 18, weight: .semibold)
    var width: CGFloat? = 80
    var monospacedDigits: Bool = false

    @State private var text: String = ""

    var body: some View {
        field
            .onAppear { text = Fmt.plain(value) }
            .onChange(of: text) { _, new in
                let v = Fmt.parse(new) ?? 0
                if v != value { value = v }
            }
            .onChange(of: value) { _, new in
                if Fmt.parse(text) != new { text = Fmt.plain(new) }
            }
    }

    @ViewBuilder
    private var field: some View {
        let base = TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .multilineTextAlignment(alignment)
            .font(monospacedDigits ? font.monospacedDigit() : font)
        if let w = width {
            base.frame(width: w)
        } else {
            base.frame(minWidth: 110)
        }
    }
}

// MARK: - 卡片

struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .fill(Theme.Palette.card)
    }
}

/// 卡片抬头：彩色图标 + 彩色类别名 ／ 灰色时间戳 + 箭头
struct CardHeader: View {
    let icon: String
    let title: String
    let color: Color
    var timestamp: String = ""
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 19)
            Text(title)
                .font(Theme.Font.cardTitle)
                .foregroundStyle(color)
            Spacer()
            if !timestamp.isEmpty {
                Text(timestamp)
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
            }
        }
    }
}

struct HealthCard<Content: View>: View {
    var padding: CGFloat = Theme.Space.md
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardBackground())
    }
}

// MARK: - 数值

struct BigMetric: View {
    let value: String
    var unit: String? = nil
    var size: CGFloat = 44

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: size, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let unit {
                Text(unit)
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// 横排指标（标签彩色 / 数值大）
struct MetricColumn: View {
    let label: String
    let value: String
    let unit: String
    let color: Color
    var over: Bool = false
    var size: CGFloat = 24
    var labelSize: CGFloat = 14
    var unitSize: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: labelSize))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: size, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(over ? Theme.Palette.warning : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(unit)
                    .font(.system(size: unitSize, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct VDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.15))
            .frame(width: 0.5, height: 32)
            .padding(.horizontal, Theme.Space.xs)
    }
}

// MARK: - 图表

/// 迷你折线（今天页右侧的走势小图）
struct MiniLine: View {
    let values: [Double]
    var color: Color = Theme.Palette.workout
    var width: CGFloat = 78
    var height: CGFloat = 36

    var body: some View {
        let lo = values.min() ?? 0
        let hi = values.max() ?? 0
        let span = max(hi - lo, 0.001)
        let inset: CGFloat = 3
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let stepX = (size.width - inset * 2) / CGFloat(values.count - 1)
            var path = Path()
            var last = CGPoint.zero
            for (i, v) in values.enumerated() {
                let x = inset + CGFloat(i) * stepX
                let y = size.height - inset - (size.height - inset * 2) * CGFloat((v - lo) / span)
                last = CGPoint(x: x, y: y)
                if i == 0 { path.move(to: last) } else { path.addLine(to: last) }
            }
            ctx.stroke(path, with: .color(color.opacity(0.85)),
                       style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            if let lastValueIndex = values.indices.last {
                let x = inset + CGFloat(lastValueIndex) * stepX
                let y = size.height - inset - (size.height - inset * 2)
                    * CGFloat((values[lastValueIndex] - lo) / span)
                let dot = CGRect(x: x - 2, y: y - 2, width: 4, height: 4)
                ctx.fill(Path(ellipseIn: dot), with: .color(color))
            }
        }
        .frame(width: width, height: height)
    }
}

// MARK: - 趋势折线图

/// 趋势折线：折线 + 面积 + 数据点 + 目标线，带 X/Y 刻度
///
/// - `zeroBased`: 摄入量/次数这类从 0 起算的指标传 true；
///   体重这种波动区间很窄的指标传 false，纵轴按实际区间自适应，差异才看得出来。
struct TrendChartView: View {
    let values: [Double]
    let labels: [String]
    var color: Color
    var unit: String = ""
    var zeroBased: Bool = false
    var target: Double? = nil
    var height: CGFloat = 180

    private var isEmptyData: Bool { values.isEmpty || values.allSatisfy { $0 == 0 } }

    private var yDomain: ClosedRange<Double> {
        let lo = values.min() ?? 0
        let hi = max(values.max() ?? 0, target ?? 0)
        if zeroBased { return 0...max(hi * 1.12, 1) }
        let span = hi - lo
        if span < 0.0001 {
            // 一周体重几乎没变时，别把纵轴拉太宽，否则永远是一条平线
            let pad = max(abs(hi) * 0.002, 0.3)
            return (lo - pad)...(hi + pad)
        }
        let pad = span * 0.35
        return (lo - pad)...(hi + pad)
    }

    /// 纵轴刻度保留几位小数：按自动刻度的步长（约为跨度的 1/4）决定
    private var yDecimals: Int {
        let step = (yDomain.upperBound - yDomain.lowerBound) / 4
        guard step > 0 else { return 0 }
        return max(0, min(3, Int(-floor(log10(step)))))
    }

    /// 横轴要显示的刻度（跳过空标签，最多 7 个）
    private var xTicks: [Int] {
        let idx = labels.indices.filter { !labels[$0].isEmpty }
        guard idx.count > 7 else { return idx }
        let stride = Double(idx.count - 1) / 6
        return (0..<7).map { idx[Int((Double($0) * stride).rounded())] }
    }

    private func yText(_ v: Double) -> String {
        let s = String(format: "%.\(yDecimals)f", v)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
    }

    var body: some View {
        VStack(spacing: 3) {
            Chart {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                AreaMark(x: .value("时间", i), y: .value(unit, v))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(colors: [color.opacity(0.22), color.opacity(0.02)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                LineMark(x: .value("时间", i), y: .value(unit, v))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(color)
                if values.count <= 14 {
                    PointMark(x: .value("时间", i), y: .value(unit, v))
                        .symbolSize(34)
                        .foregroundStyle(color)
                }
            }
            if let t = target, t > 0 {
                RuleMark(y: .value("目标", t))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(color.opacity(0.55))
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    .foregroundStyle(Color.secondary.opacity(0.28))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(yText(v))
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            if isEmptyData {
                Text("暂无数据").font(Theme.Font.caption).foregroundStyle(.secondary)
            }
        }
        .frame(height: height - 18)
        .clipped()

            HStack(spacing: 0) {
                ForEach(xTicks, id: \.self) { i in
                    Text(labels[i])
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.leading, 26)
            .padding(.trailing, 2)
        }
    }
}

// MARK: - 趋势区块（日/周/月/年 + 头部数值 + 折线）

/// 体重页、饮水页、饮食页、日历趋势共用的一份趋势统计，避免各写一套
struct TrendBlock: View {
    @Binding var granularity: TrendGranularity
    let trend: TrendData
    var color: Color
    var unit: String
    var zeroBased: Bool = false
    var target: Double? = nil
    /// 头部数值的格式（体重按整数、饮水按升保留两位之类）
    var headFormatter: ((Double?) -> String)? = nil
    /// 图表卡片里额外的控件，比如指标切换
    var picker: AnyView? = nil
    var chartHeight: CGFloat = 180

    private var headText: String {
        if let f = headFormatter { return f(trend.headValue) }
        return trend.headValue.map { String(format: "%.0f", $0) } ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            SegmentedPill(items: TrendGranularity.titles, selection: Binding(
                get: { granularity.rawValue },
                set: { granularity = TrendGranularity(rawValue: $0) ?? .week }
            ))

            VStack(alignment: .leading, spacing: 2) {
                Text(granularity.headLabel)
                    .font(Theme.Font.label).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(headText)
                        .font(.system(size: 32, weight: .bold)).monospacedDigit()
                    Text(unit)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                }
                Text(trend.rangeText).font(Theme.Font.caption).foregroundStyle(.secondary)
            }

            HealthCard(padding: 14) {
                if let picker { picker }
                TrendChartView(values: trend.values, labels: trend.labels,
                               color: color, unit: unit,
                               zeroBased: zeroBased, target: target,
                               height: chartHeight)
            }
        }
    }
}

/// 进度条
struct ThinBar: View {
    let progress: Double
    var color: Color
    var height: CGFloat = 7
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Palette.chartBar)
                Capsule()
                    .fill(color)
                    .frame(width: min(1, max(0, progress)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

// MARK: - 按钮

struct FloatingCircleButton: View {
    let icon: String
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(.secondarySystemGroupedBackground)))
        }
        .buttonStyle(.plain)
    }
}

/// 主操作按钮（胶囊实心）
struct PrimaryButton: View {
    let title: String
    var color: Color
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(color, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// 分段控制器
struct SegmentedPill: View {
    let items: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                Button {
                    withAnimation(.snappy(duration: 0.15)) { selection = i }
                } label: {
                    Text(item)
                        .font(.system(size: 15, weight: selection == i ? .semibold : .regular))
                        .foregroundStyle(selection == i ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background {
                            if selection == i {
                                Capsule().fill(Color(.secondarySystemGroupedBackground))
                                    .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.Palette.controlFill))
    }
}

// MARK: - 行

struct GroupTitle: View {
    let title: String
    var body: some View {
        Text(title)
            .font(Theme.Font.sectionTitle)
            .padding(.leading, Theme.Space.xxs)
    }
}

/// 设置列表行
struct SettingRow: View {
    let icon: String
    let color: Color
    let title: String
    var detail: String = ""
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: Theme.Space.sm) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(title).font(Theme.Font.body)
            Spacer()
            Text(detail).font(Theme.Font.caption).foregroundStyle(.secondary).lineLimit(1)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
            }
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

// MARK: - 底部 Tab Bar

enum MainTab: String, CaseIterable, Identifiable {
    case today = "今日"
    case history = "日历"
    case profile = "个人"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .today: return "square.grid.2x2.fill"
        case .history: return "calendar"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

struct FloatingTabBar: View {
    @Binding var selection: MainTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { tab in
                let on = selection == tab
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon).font(.system(size: 21, weight: .semibold))
                        Text(tab.rawValue).font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if on { Capsule().fill(Color.accentColor.opacity(0.10)) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background {
            Capsule()
                .fill(.regularMaterial)
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.5))
        }
        .padding(.horizontal, 56)
    }
}

// MARK: - 空状态

struct EmptyHint: View {
    let title: String
    let action: String
    var body: some View {
        VStack(spacing: Theme.Space.xs) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.quaternary)
            Text(title).font(Theme.Font.caption).foregroundStyle(.secondary)
            Text(action).font(Theme.Font.caption.weight(.semibold)).foregroundStyle(.tint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.md)
    }
}
