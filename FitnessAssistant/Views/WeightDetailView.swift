import SwiftUI
import SwiftData

// ============================================================
//  体重页：录入 + 趋势 同一页
// ============================================================

struct WeightDetailView: View {
    let date: Date

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.date, order: .reverse) private var allWeights: [WeightEntry]
    @Query private var settingsList: [AppSettings]

    @State private var granularity = TrendGranularity.week
    @State private var input: Double = 0
    @State private var loaded = false

    private var repo: Repository { Repository(context: ctx) }
    private var unit: WeightUnit { settingsList.first?.weightUnit ?? .jin }

    private var todayEntry: WeightEntry? {
        allWeights.first { DayKey.isSameDay($0.date, date) }
    }

    private var trend: TrendData {
        TrendData(anchor: date, granularity: granularity) { d in
            // 无记录的日沿用最近一次，柱状图不断档
            let kg = allWeights.first { DayKey.isSameDay($0.date, d) }?.weightKg
                ?? allWeights.first { $0.date <= d }?.weightKg
            return kg.map { unit.display($0) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    inputCard
                    trendSection
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, Theme.Space.xs)
            }
            .background(Theme.Palette.background)
            .navigationTitle("体重")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { save(); dismiss() }
                }
            }
        }
        .onAppear(perform: load)
    }

    private var inputCard: some View {
        HealthCard {
            CardHeader(icon: "scalemass.fill", title: "今天",
                       color: Theme.Palette.weight, timestamp: Fmt.date(date),
                       showsChevron: false)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                NumberTextField(value: $input, alignment: .center,
                                font: .system(size: 44, weight: .bold),
                                width: nil, monospacedDigits: true)
                Text(unit.rawValue)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

            if let last = allWeights.first {
                Text("上次 \(unit.format(last.weightKg)) \(unit.rawValue) · \(Fmt.date(last.date))")
                    .font(Theme.Font.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let w = todayEntry { input = unit.display(w.weightKg) }
        else if let last = allWeights.first { input = unit.display(last.weightKg) }
        else { input = 140 }
    }

    private func save() {
        guard input > 0 else { return }
        repo.upsertWeight(on: date, kg: unit.toKg(input))
    }

    private var trendSection: some View {
        TrendBlock(granularity: $granularity, trend: trend,
                   color: Theme.Palette.weight, unit: unit.rawValue,
                   zeroBased: false,
                   headFormatter: { $0.map { String(format: "%.0f", $0) } ?? "—" })
    }
}
