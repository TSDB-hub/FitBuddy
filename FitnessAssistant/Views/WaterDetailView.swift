import SwiftUI
import SwiftData

// ============================================================
//  饮水页：录入 + 趋势 同一页
// ============================================================

struct WaterDetailView: View {
    let date: Date

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WaterLog.date, order: .reverse) private var allWaters: [WaterLog]

    @State private var granularity = TrendGranularity.week
    @State private var amount = 350

    private var repo: Repository { Repository(context: ctx) }

    private var todayLog: WaterLog? {
        allWaters.first { DayKey.isSameDay($0.date, date) }
    }
    private var totalML: Int { todayLog?.totalML ?? 0 }
    private var target: MacroTarget? { repo.targets(on: date) }

    /// 统一按升展示
    private var trend: TrendData {
        TrendData(anchor: date, granularity: granularity) { d in
            let ml = allWaters.first { DayKey.isSameDay($0.date, d) }?.totalML ?? 0
            return ml > 0 ? Double(ml) / 1000 : nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    todayCard
                    trendSection
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, Theme.Space.xs)
            }
            .background(Theme.Palette.background)
            .navigationTitle("饮水")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }

    private var todayCard: some View {
        HealthCard {
            CardHeader(icon: "drop.fill", title: "今天",
                       color: Theme.Palette.water, timestamp: Fmt.date(date),
                       showsChevron: false)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(Fmt.water(totalML))
                    .font(.system(size: 44, weight: .bold))
                    .monospacedDigit()
                Text(target.map { "L / \(Fmt.water(Int($0.waterML)))L" } ?? "L")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            if let t = target, t.waterML > 0 {
                VStack(spacing: 5) {
                    ThinBar(progress: Double(totalML) / t.waterML, color: Theme.Palette.water, height: 8)
                    HStack {
                        Text("\(totalML) ml")
                            .font(Theme.Font.caption)
                        Spacer()
                        Text("\(Int((Double(totalML) / t.waterML * 100).rounded()))%")
                            .font(Theme.Font.caption)
                    }
                    .foregroundStyle(.secondary)
                }
            }

            // 单行：输入框 + 单位 + 添加
            HStack(spacing: 0) {
                TextField("0", value: $amount, format: .number.precision(.fractionLength(0)))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 20, weight: .semibold))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)

                Text("ml")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 12)

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 1, height: 22)

                Button {
                    guard amount > 0 else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    repo.addWater(on: date, ml: amount)
                } label: {
                    Text("添加")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.Palette.water)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                }
                .buttonStyle(.plain)
            }
            .background(Theme.Palette.controlFill, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Theme.Palette.water.opacity(0.25), lineWidth: 1)
            )

            if totalML > 0 {
                Button(role: .destructive) {
                    if let log = todayLog { log.totalML = 0; repo.save() }
                } label: {
                    Text("清零").font(.system(size: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var trendSection: some View {
        TrendBlock(granularity: $granularity, trend: trend,
                   color: Theme.Palette.water, unit: "L",
                   zeroBased: true,
                   target: target.map { Double($0.waterML) / 1000 },
                   headFormatter: { $0.map { Fmt.water(Int(($0 * 1000).rounded())) } ?? "0" })
    }
}
