import SwiftUI
import SwiftData

// ============================================================
//  HistoryView — 日历 / 趋势 双视图
// ============================================================

struct HistoryView: View {
    @Environment(\.modelContext) private var ctx

    @State private var mode = 0                 // 0 日历 1 趋势
    @State private var monthAnchor = DayKey.startOfMonth(.now)
    @State private var selectedDay = DayKey.normalize(.now)

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                Text("日历").font(Theme.Font.pageTitle)
                SegmentedPill(items: ["视图", "趋势"], selection: $mode)

                if mode == 0 {
                    CalendarSection(monthAnchor: $monthAnchor, selectedDay: $selectedDay)
                } else {
                    TrendSection(selectedDay: $selectedDay)
                }
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.top, Theme.Space.xs)
            .padding(.bottom, 170)
        }
        .background(Theme.Palette.background)
    }
}

// MARK: - 日历

struct CalendarSection: View {
    @Binding var monthAnchor: Date
    @Binding var selectedDay: Date
    @Environment(\.modelContext) private var ctx

    // 订阅这些表：录完当天数据回到日历，格子和下方汇总要立刻变，而不是等切一次日期
    @Query private var allWorkouts: [WorkoutSession]
    @Query private var allRestDays: [RestDayOverride]
    @Query private var allWeights: [WeightEntry]
    @Query private var allMeals: [Meal]
    @Query private var allWaters: [WaterLog]

    @State private var sheet: TodaySheet?

    private var repo: Repository { Repository(context: ctx) }

    private let weekdaySymbols = ["日", "一", "二", "三", "四", "五", "六"]

    // 从 @Query 结果里按日期过滤：数据一变视图立刻跟着变，不用切一次日期
    private func workouts(on d: Date) -> [WorkoutSession] {
        allWorkouts.filter { DayKey.isSameDay($0.date, d) }
    }
    private func weight(on d: Date) -> WeightEntry? {
        allWeights.first { DayKey.isSameDay($0.date, d) }
    }
    private func water(on d: Date) -> WaterLog? {
        allWaters.first { DayKey.isSameDay($0.date, d) }
    }
    private func meals(on d: Date) -> [Meal] {
        allMeals.filter { DayKey.isSameDay($0.date, d) }
    }
    private func isManualRest(_ d: Date) -> Bool {
        allRestDays.contains { DayKey.isSameDay($0.date, d) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            monthHeader
            monthGrid
            daySummaryCard
            weekBodyCard
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .workout: WorkoutEntryView(date: selectedDay) { sheet = nil }
            case .body: BodyEntryView(date: selectedDay)
            case .food: FoodEntryView(date: selectedDay)
            case .workoutDetail(let w): WorkoutDetailView(session: w)
            case .weightDetail: WeightDetailView(date: selectedDay)
            case .water: WaterDetailView(date: selectedDay)
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                withAnimation(.snappy) { shiftMonth(-1) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 34)
            }
            .buttonStyle(.plain)

            Spacer()
            Text(monthTitle).font(.system(size: 19, weight: .bold))
            Spacer()

            Button {
                withAnimation(.snappy) { shiftMonth(1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 34)
            }
            .buttonStyle(.plain)
        }
    }

    private var monthTitle: String {
        let c = DayKey.calendar.dateComponents([.year, .month], from: monthAnchor)
        return "\(c.year ?? 0)年\(c.month ?? 0)月"
    }

    private func shiftMonth(_ delta: Int) {
        monthAnchor = DayKey.calendar.date(byAdding: .month, value: delta, to: monthAnchor) ?? monthAnchor
    }

    private var monthGrid: some View {
        HealthCard(padding: 12) {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(weekdaySymbols, id: \.self) { d in
                        Text(d).font(Theme.Font.tiny).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }

                let leading = leadingBlanks
                let days = daysInMonth
                ForEach(0..<weekRows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { col in
                            let idx = row * 7 + col
                            let day = idx - leading + 1
                            if day >= 1 && day <= days {
                                dayCell(day)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 44)
                            }
                        }
                    }
                }
            }
        }
    }

    private var leadingBlanks: Int {
        let comps = DayKey.calendar.dateComponents([.year, .month], from: monthAnchor)
        let first = DayKey.calendar.date(from: comps) ?? monthAnchor
        return DayKey.calendar.component(.weekday, from: first) - 1
    }

    private var daysInMonth: Int {
        DayKey.calendar.range(of: .day, in: .month, for: monthAnchor)?.count ?? 30
    }

    private var weekRows: Int {
        Int(ceil(Double(leadingBlanks + daysInMonth) / 7.0))
    }

    private func date(for day: Int) -> Date {
        var comps = DayKey.calendar.dateComponents([.year, .month], from: monthAnchor)
        comps.day = day
        return DayKey.calendar.date(from: comps) ?? monthAnchor
    }

    private func dayCell(_ day: Int) -> some View {
        let d = date(for: day)
        let dayWorkouts = workouts(on: d)
        let hasWorkout = !dayWorkouts.isEmpty
        let isToday = DayKey.isSameDay(d, .now)
        let isSelected = DayKey.isSameDay(d, selectedDay)

        let planDay = repo.planDay(for: d)
        let isManualRest = isManualRest(d)

        let isCycleRest = planDay?.restReason == .cycle
        let today = DayKey.normalize(.now)

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.snappy(duration: 0.15)) { selectedDay = DayKey.normalize(d) }
        } label: {
            VStack(spacing: 2) {
                Text("\(day)")
                    .font(.system(size: 16, weight: isToday ? .semibold : .regular))
                    .foregroundStyle(isToday ? Color.white : Color.primary)
                    .frame(width: 30, height: 30)
                    .background {
                        if isToday { Circle().fill(Color.accentColor) }
                    }
                    .overlay {
                        if isSelected && !isToday {
                            Circle().strokeBorder(Color.accentColor.opacity(0.5), lineWidth: 1.5)
                        }
                    }

                // 只标真实发生的事：有训练显示块名，标了休息显示「休」，未来的空档不预告
                Group {
                    if hasWorkout {
                        let recorded = dayWorkouts.first?.blockName ?? ""
                        // 休息日照练时没有块名，用计划推到的下一个分化补上
                        let label = recorded.isEmpty ? (planDay?.blockName ?? "已练") : recorded
                        planTag(label)
                    } else if isManualRest {
                        restTag
                    } else if isCycleRest, d <= today {
                        restTag
                    } else {
                        Color.clear.frame(width: 1, height: 12)
                    }
                }
                .frame(height: 12)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .frame(maxHeight: 44, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 休息日标签
    private var restTag: some View {
        Text("休")
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 12)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.secondary.opacity(0.12))
            )
            .frame(height: 12)
    }

    /// 日历格里的训练标签：固定高度、绝不换行，避免撑高格子
    private func planTag(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(Theme.Palette.workout)
            .lineLimit(1)
            .truncationMode(.tail)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .frame(height: 12)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.Palette.workout.opacity(0.13))
            )
            .frame(height: 12)
    }

    private var daySummaryCard: some View {
        let dayWorkouts = workouts(on: selectedDay)
        let dayMeals = meals(on: selectedDay)
        let dayWeight = weight(on: selectedDay)
        let dayWater = water(on: selectedDay)
        let hasFood = dayMeals.contains { !$0.items.isEmpty }
        let kcal = dayMeals.reduce(0) { $0 + $1.kcal }
        let waterML = dayWater?.totalML ?? 0
        let planDay = repo.planDay(for: selectedDay)
        let isFuture = selectedDay > DayKey.normalize(.now)
        return HealthCard {
            CardHeader(icon: "calendar", title: Fmt.date(selectedDay),
                       color: Theme.Palette.plan, timestamp: Fmt.weekday(selectedDay),
                       showsChevron: false)
            VStack(spacing: Theme.Space.sm) {
                line(icon: "scalemass.fill", color: Theme.Palette.weight, title: "体重",
                     value: weightValue(dayWeight),
                     missing: dayWeight == nil) {
                    sheet = .weightDetail
                }
                Divider()
                line(icon: "fork.knife", color: Theme.Palette.diet, title: "饮食",
                     value: hasFood ? "\(Fmt.int(kcal)) 千卡" : "未记录",
                     missing: !hasFood) { sheet = .food }
                Divider()
                line(icon: "drop.fill", color: Theme.Palette.water, title: "饮水",
                     value: waterML > 0 ? "\(Fmt.water(waterML))L" : "未记录",
                     missing: waterML == 0) { sheet = .water }
                Divider()
                line(icon: "dumbbell.fill", color: Theme.Palette.workout, title: "训练",
                     value: workoutValue(workouts: dayWorkouts, planDay: planDay, isFuture: isFuture),
                     missing: dayWorkouts.isEmpty) { sheet = .workout }
            }
        }
    }

    /// 当天体重
    private func weightValue(_ entry: WeightEntry?) -> String {
        guard let entry else { return "未记录" }
        let unit = repo.settings().weightUnit
        return "\(unit.format(entry.weightKg)) \(unit.rawValue)"
    }

    private func workoutValue(workouts dayWorkouts: [WorkoutSession],
                              planDay: PlanDay?, isFuture: Bool) -> String {
        if !dayWorkouts.isEmpty {
            let names = dayWorkouts.map { $0.blockName }.filter { !$0.isEmpty }
            if !names.isEmpty { return names.joined(separator: " + ") }
            return planDay?.blockName ?? "已记录"
        }
        if isManualRest(selectedDay) { return "休息" }
        if planDay?.restReason == .manual { return "休息" }
        if planDay?.restReason == .cycle, !isFuture { return "循环休息" }
        return "未记录"
    }

    private func line(icon: String, color: Color, title: String, value: String,
                      missing: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color).frame(width: 19)
                Text(title).font(Theme.Font.body).foregroundStyle(.primary)
                Spacer()
                Text(value)
                    .font(Theme.Font.caption)
                    .foregroundStyle(missing ? Color.secondary.opacity(0.5) : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var weekBodyCard: some View {
        let bm = repo.bodyMeasurement(weekOf: selectedDay)
        let fields = repo.settings().bodyFields
        let values = bm?.fields ?? [:]
        return HealthCard {
            CardHeader(icon: "figure", title: "身体数据",
                       color: Theme.Palette.body,
                       timestamp: bm.map { weekRange($0.weekStart) } ?? "本周未记录")
            HStack(spacing: 0) {
                ForEach(Array(fields.enumerated()), id: \.offset) { i, f in
                    if i > 0 { VDivider() }
                    MetricColumn(label: f,
                                 value: values[f].map { String(format: "%.0f", $0) } ?? "—",
                                 unit: "cm", color: Theme.Palette.body, size: 28)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { sheet = .body }
    }
}

// MARK: - 趋势

struct TrendSection: View {
    @Binding var selectedDay: Date
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Meal.date, order: .reverse) private var allMeals: [Meal]
    @Query(sort: \WaterLog.date, order: .reverse) private var allWaters: [WaterLog]
    @Query(sort: \WeightEntry.date, order: .reverse) private var allWeights: [WeightEntry]

    @State private var granularity = TrendGranularity.week
    @State private var metric = TrendMetric.weight

    private var repo: Repository { Repository(context: ctx) }
    private var unit: WeightUnit { repo.settings().weightUnit }
    private var dietStats: DietStats { DietStats(meals: allMeals) }

    private var tint: Color {
        switch metric {
        case .kcal: return Theme.Palette.workout
        case .water: return Theme.Palette.water
        case .weight: return Theme.Palette.weight
        default: return Theme.Palette.diet
        }
    }

    private func dayValue(_ d: Date) -> Double? {
        switch metric {
        case .water:
            let ml = allWaters.first { DayKey.isSameDay($0.date, d) }?.totalML ?? 0
            return ml > 0 ? Double(ml) / 1000 : nil
        case .weight:
            // 无记录的日子沿用最近一次，折线不断档
            let kg = allWeights.first { DayKey.isSameDay($0.date, d) }?.weightKg
                ?? allWeights.first { $0.date <= d }?.weightKg
            return kg.map { unit.display($0) }
        default:
            return metric.dietMetric.flatMap { dietStats.dayTotal($0, on: d) }
        }
    }

    private var trend: TrendData {
        if let m = metric.dietMetric {
            return dietStats.trend(m, anchor: selectedDay, granularity: granularity)
        }
        return TrendData(anchor: selectedDay, granularity: granularity, value: dayValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            TrendBlock(granularity: $granularity, trend: trend, color: tint,
                       unit: metric.unit(unit),
                       zeroBased: metric != .weight,
                       headFormatter: { $0.map { String(format: "%.0f", $0) } ?? "0" },
                       picker: AnyView(
                           Picker("", selection: $metric) {
                               ForEach(TrendMetric.allCases) { m in
                                   Text(m.name).tag(m)
                               }
                           }
                           .pickerStyle(.menu)
                           .tint(tint)
                       ))

        }
    }
}
