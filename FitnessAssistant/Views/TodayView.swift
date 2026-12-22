import SwiftUI
import SwiftData

// ============================================================
//  TodayView — 今日总览
//  单个 sheet 通过 enum 驱动（多个 .sheet 会互相抢占导致失效）
// ============================================================

enum TodaySheet: Identifiable {
    case workout
    case body
    case food
    case water
    case workoutDetail(WorkoutSession)
    case weightDetail

    var id: String {
        switch self {
        case .workout: return "workout"
        case .body: return "body"
        case .food: return "food"
        case .water: return "water"
        case .workoutDetail(let s): return "wd-\(s.persistentModelID.hashValue)"
        case .weightDetail: return "weightDetail"
        }
    }
}

struct TodayView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var settingsList: [AppSettings]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \WaterLog.date, order: .reverse) private var waters: [WaterLog]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var allWorkouts: [WorkoutSession]
    @Query(sort: \Meal.date, order: .reverse) private var allMeals: [Meal]
    @Query(sort: \BodyMeasurement.weekStart, order: .reverse) private var allBodies: [BodyMeasurement]

    @State private var today = DayKey.normalize(.now)
    @State private var sheet: TodaySheet?

    private var repo: Repository { Repository(context: ctx) }
    private var settings: AppSettings? { settingsList.first }

    // 从 @Query 结果里按日期过滤，保证添加后视图自动刷新
    private var workouts: [WorkoutSession] { allWorkouts.filter { DayKey.isSameDay($0.date, today) } }
    private var meals: [Meal] { allMeals.filter { DayKey.isSameDay($0.date, today) } }
    private var weight: WeightEntry? { weights.first { DayKey.isSameDay($0.date, today) } }
    private var water: WaterLog? { waters.first { DayKey.isSameDay($0.date, today) } }
    private var bodyMeasure: BodyMeasurement? { allBodies.first { DayKey.isSameDay($0.weekStart, DayKey.startOfWeek(today)) } }

    private var summary: DaySummary {
        DaySummary(
            date: today,
            hasWorkout: !workouts.isEmpty,
            hasFood: meals.contains { !$0.items.isEmpty },
            hasWeight: weight != nil,
            hasBody: bodyMeasure != nil,
            carbs: meals.reduce(0) { $0 + $1.carbs },
            protein: meals.reduce(0) { $0 + $1.protein },
            fat: meals.reduce(0) { $0 + $1.fat },
            waterML: water?.totalML ?? 0,
            kcal: meals.reduce(0) { $0 + $1.kcal }
        )
    }

    private var target: MacroTarget? { repo.targets(on: today) }
    private var totalWaterML: Int { water?.totalML ?? 0 }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                header
                overviewCard
                workoutCard
                dietCard
                waterCard
                weightCard
                bodyCard
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.top, Theme.Space.xs)
            .padding(.bottom, 170)
        }
        .background(Theme.Palette.background)
        .sheet(item: $sheet) { s in
            switch s {
            case .workout:
                WorkoutEntryView(date: today) { sheet = nil }
            case .body:
                BodyEntryView(date: today)
            case .food:
                FoodEntryView(date: today)
            case .water:
                WaterDetailView(date: today)
            case .workoutDetail(let w):
                WorkoutDetailView(session: w)
            case .weightDetail:
                WeightDetailView(date: today)
            }
        }
        .onAppear {
            today = DayKey.normalize(.now)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-workout") { sheet = .workout }
            #endif
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("今日").font(Theme.Font.pageTitle)
            Text("\(Fmt.date(today)) \(Fmt.weekday(today))")
                .font(Theme.Font.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 今日总览

    private var overviewCard: some View {
        HealthCard(padding: 20) {
            CardHeader(icon: "chart.bar.fill", title: "今日总览",
                       color: Theme.Palette.diet, timestamp: Fmt.date(today),
                       showsChevron: false)
            HStack(alignment: .center, spacing: Theme.Space.xs) {
                MetricColumn(label: "碳水", value: Fmt.g(summary.carbs), unit: "g",
                             color: Theme.Palette.diet, over: isOver(summary.carbs, target?.carbs),
                             size: 36, labelSize: 17, unitSize: 15)
                MetricColumn(label: "蛋白质", value: Fmt.g(summary.protein), unit: "g",
                             color: Theme.Palette.diet, over: isOver(summary.protein, target?.protein),
                             size: 36, labelSize: 17, unitSize: 15)
                MetricColumn(label: "脂肪", value: Fmt.g(summary.fat), unit: "g",
                             color: Theme.Palette.diet, over: isOver(summary.fat, target?.fat),
                             size: 36, labelSize: 17, unitSize: 15)
                MetricColumn(label: "饮水", value: Fmt.water(totalWaterML), unit: "L",
                             color: Theme.Palette.water,
                             size: 36, labelSize: 17, unitSize: 15)
                    .contentShape(Rectangle())
                    .onTapGesture { sheet = .water }
            }
            .padding(.top, 4)
        }
    }

    private func isOver(_ v: Double, _ t: Double?) -> Bool {
        guard let t, t > 0 else { return false }
        return v > t * 1.05
    }

    // MARK: 训练

    private var workoutCard: some View {
        let planDay = repo.planDay(for: today)
        let plannedName = workouts.first?.blockName ?? planDay?.blockName
        return HealthCard {
            HStack {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Palette.workout)
                    .frame(width: 19)
                Text("训练").font(Theme.Font.cardTitle).foregroundStyle(Theme.Palette.workout)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
            }

            if let w = workouts.first {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(w.blockName.isEmpty ? "自由训练" : w.blockName)
                            .font(.system(size: 22, weight: .bold))
                        Text("\(w.exercises.count) 个动作")
                            .font(Theme.Font.caption)
                            .foregroundStyle(.secondary)
                    }
                    // 动作名一行、组数明细一行：明细再长也只在第二行折行，不会把左边名字挤扁
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(w.sortedExercises) { e in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.name)
                                    .font(.system(size: 15, weight: .medium))
                                Text(e.summary)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            } else if let name = plannedName {
                // 不预先放出计划动作，动作由用户自己添加
                Text(name).font(.system(size: 22, weight: .bold))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("休息日").font(.system(size: 22, weight: .bold))
                    if let next = repo.activePlan().flatMap({
                        PlanEngine.nextTraining(after: today, plan: $0,
                                                manualRestDays: repo.manualRestDays(),
                                                trainedDays: repo.trainedDays())
                    }) {
                        Text("下次：\(Fmt.date(next.date)) \(next.blockName ?? "")")
                            .font(Theme.Font.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { sheet = .workout }
    }

    // MARK: 饮食

    private var dietCard: some View {
        HealthCard {
            CardHeader(icon: "fork.knife", title: "饮食",
                       color: Theme.Palette.diet,
                       timestamp: summary.hasFood ? "今天" : "未记录")
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    BigMetric(value: Fmt.int(summary.kcal), unit: "千卡", size: 40)
                }
                Spacer()
                MiniLine(values: weeklyDietSpark, color: Theme.Palette.diet)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { sheet = .food }
    }

    private var weeklyDietSpark: [Double] {
        let cal = DayKey.calendar
        return (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: -6 + i, to: today) ?? today
            return allMeals.filter { DayKey.isSameDay($0.date, d) }.reduce(0) { $0 + $1.kcal }
        }
    }

    // MARK: 饮水

    private var waterCard: some View {
        HealthCard {
            CardHeader(icon: "drop.fill", title: "饮水",
                       color: Theme.Palette.water,
                       timestamp: (water?.totalML ?? 0) > 0 ? "今天" : "未记录")
                .onTapGesture { sheet = .water }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(Fmt.water(water?.totalML ?? 0))
                            .font(.system(size: 40, weight: .bold))
                            .monospacedDigit()
                        if let t = target {
                            Text("L / \(Fmt.water(Int(t.waterML)))L")
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                        } else {
                            Text("L").font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }
                    if let t = target, t.waterML > 0 {
                        ThinBar(progress: Double(water?.totalML ?? 0) / t.waterML,
                                color: Theme.Palette.water)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture { sheet = .water }
        }
    }

    // MARK: 体重

    private var weightCard: some View {
        HealthCard {
            CardHeader(icon: "scalemass.fill", title: "体重",
                       color: Theme.Palette.weight,
                       timestamp: weight != nil ? "今天" : "未记录")
                .onTapGesture { sheet = .weightDetail }
            HStack(alignment: .bottom) {
                if let w = weight, let s = settings {
                    BigMetric(value: s.weightUnit.format(w.weightKg), unit: s.weightUnit.rawValue, size: 40)
                } else {
                    Text("—").font(.system(size: 40, weight: .bold)).foregroundStyle(.secondary)
                }
                Spacer()
                MiniLine(values: weightSpark, color: Theme.Palette.weight)
            }
            .contentShape(Rectangle())
            .onTapGesture { sheet = .weightDetail }
        }
    }

    private var weightSpark: [Double] {
        let vals = weights.prefix(7).reversed().map(\.weightKg)
        guard let minV = vals.min(), let maxV = vals.max(), maxV > minV else {
            return vals.isEmpty ? [0, 0, 0, 0, 0, 0, 0] : Array(repeating: 0.5, count: vals.count)
        }
        return vals.map { 0.2 + 0.8 * ($0 - minV) / (maxV - minV) }
    }

    // MARK: 身体数据

    private var bodyCard: some View {
        let fields = settings?.bodyFields ?? ["胸围", "腰围", "臂围"]
        let values = bodyMeasure?.fields ?? [:]
        return HealthCard {
            CardHeader(icon: "figure", title: "身体数据",
                       color: Theme.Palette.body,
                       timestamp: bodyMeasure.map { weekRange($0.weekStart) } ?? "本周未记录")
            HStack(spacing: 0) {
                ForEach(Array(fields.prefix(3).enumerated()), id: \.offset) { i, name in
                    if i > 0 { VDivider() }
                    MetricColumn(
                        label: name,
                        value: values[name].map { String(format: "%.0f", $0) } ?? "—",
                        unit: fieldUnit(name),
                        color: Theme.Palette.body,
                        size: 26
                    )
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { sheet = .body }
    }
}

/// 周范围文案：11月10日 – 11月16日
func weekRange(_ weekStart: Date) -> String {
    let end = DayKey.calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
    return "\(Fmt.date(weekStart)) – \(Fmt.date(end))"
}

func fieldUnit(_ name: String) -> String {
    name.contains("体重") ? "kg" : "cm"
}