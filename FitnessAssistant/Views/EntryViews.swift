import SwiftUI
import SwiftData

// ============================================================
//  录入界面
//  统一形态：全屏 sheet + ×/✓ 浮动圆钮 + 居中图标 + 表单卡
// ============================================================

// MARK: - Sheet 外壳

struct EntryShell<Content: View>: View {
    let icon: String
    let title: String
    let color: Color
    let onCancel: () -> Void
    let onSave: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: Theme.Space.lg) {
                HStack {
                    FloatingCircleButton(icon: "xmark", action: onCancel)
                    Spacer()
                    FloatingCircleButton(icon: "checkmark", action: onSave)
                }
                .padding(.top, Theme.Space.xs)

                VStack(spacing: Theme.Space.sm) {
                    Image(systemName: icon)
                        .font(.system(size: 32))
                        .foregroundStyle(color)
                        .frame(width: 80, height: 80)
                        .background(Circle().fill(Theme.Palette.card))
                    Text(title).font(.system(size: 28, weight: .bold))
                }
                .padding(.top, Theme.Space.xs)

                content
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.bottom, 40)
        }
        .background(Theme.Palette.background)
    }
}

/// 表单行外壳
struct FormRow<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content
    var body: some View {
        HStack {
            Text(label).font(Theme.Font.body).foregroundStyle(.secondary)
            Spacer()
            content
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 12)
    }
}

// MARK: - 身体数据录入

struct BodyEntryView: View {
    let date: Date
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsList: [AppSettings]

    @State private var values: [String: Double] = [:]
    @State private var height: Double = 0
    @State private var weight: Double = 0
    @State private var loaded = false

    private var repo: Repository { Repository(context: ctx) }
    private var fields: [String] { settingsList.first?.bodyFields ?? ["胸围", "腰围", "臂围"] }
    private var unit: WeightUnit { settingsList.first?.weightUnit ?? .jin }

    var body: some View {
        EntryShell(icon: "figure", title: "身体数据",
                   color: Theme.Palette.body,
                   onCancel: { dismiss() },
                   onSave: { saveAndClose() }) {
            // 周范围
            HealthCard(padding: 0) {
                FormRow(label: "日期区间") {
                    Text(weekRange(DayKey.startOfWeek(date)))
                        .font(Theme.Font.body)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Theme.Palette.controlFill, in: Capsule())
                }
            }

            // 身高体重
            HealthCard(padding: 0) {
                numRow("身高", value: $height, unit: "cm")
                Divider().padding(.horizontal, Theme.Space.md)
                numRow("体重", value: $weight, unit: unit.rawValue)
            }

            // 围度
            HealthCard(padding: 0) {
                ForEach(Array(fields.enumerated()), id: \.offset) { i, f in
                    if i > 0 { Divider().padding(.horizontal, Theme.Space.md) }
                    numRow(f, value: Binding(
                        get: { values[f] ?? 0 },
                        set: { values[f] = $0 }
                    ), unit: "cm")
                }
            }
        }
        .onAppear(perform: load)
    }

    private func numRow(_ label: String, value: Binding<Double>, unit: String) -> some View {
        HStack {
            Text(label).font(Theme.Font.body)
            Spacer()
            NumberTextField(value: value,
                            font: .system(size: 20, weight: .semibold), width: 90)
            Text(unit).font(Theme.Font.caption).foregroundStyle(.secondary)
                .frame(width: 30, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 12)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        values = repo.bodyMeasurement(weekOf: date)?.fields ?? [:]
        height = settingsList.first?.heightCm ?? 0
        if let w = repo.weight(on: date) { weight = unit.display(w.weightKg) }
        else if let last = repo.recentWeights(limit: 1).first { weight = unit.display(last.weightKg) }
    }

    private func saveAndClose() {
        // 身高写设置
        if let st = settingsList.first, height > 0 { st.heightCm = height; repo.save() }
        // 体重写当天
        if weight > 0 { repo.upsertWeight(on: date, kg: unit.toKg(weight)) }
        // 围度写本周
        let filtered = values.filter { $0.value > 0 }
        if !filtered.isEmpty { repo.upsertBodyMeasurement(weekOf: date, fields: filtered) }
        NotificationScheduler.reschedule(context: ctx)
        dismiss()
    }
}

// MARK: - 饮食录入
/// 饮食页：当日汇总 + 三餐列表 + 添加
struct FoodEntryView: View {
    let date: Date
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Meal.date, order: .reverse) private var allMeals: [Meal]

    @State private var addingSlot: MealSlot? = nil
    @State private var granularity = TrendGranularity.week
    @State private var metric = DietMetric.carbs

    private var repo: Repository { Repository(context: ctx) }
    private var target: MacroTarget? { repo.targets(on: date) }
    /// 与日历趋势页共用同一份饮食统计
    private var dietStats: DietStats { DietStats(meals: allMeals) }

    /// 只看当天，@Query 变动时自动刷新
    private var mealsToday: [Meal] { allMeals.filter { DayKey.isSameDay($0.date, date) } }

    private var summary: DaySummary {
        DaySummary(date: date,
                   hasWorkout: false,
                   hasFood: mealsToday.contains { !$0.items.isEmpty },
                   hasWeight: false, hasBody: false,
                   carbs: mealsToday.reduce(0) { $0 + $1.carbs },
                   protein: mealsToday.reduce(0) { $0 + $1.protein },
                   fat: mealsToday.reduce(0) { $0 + $1.fat },
                   waterML: 0,
                   kcal: mealsToday.reduce(0) { $0 + $1.kcal })
    }

    var body: some View {
        EntryShell(icon: "fork.knife", title: "饮食",
                   color: Theme.Palette.diet,
                   onCancel: { dismiss() },
                   onSave: { NotificationScheduler.reschedule(context: ctx); dismiss() }) {
            // 当日汇总 + 目标对照
            HealthCard {
                HStack(spacing: 0) {
                    macroCol("碳水", summary.carbs, target?.carbs, "g")
                    VDivider()
                    macroCol("蛋白质", summary.protein, target?.protein, "g")
                    VDivider()
                    macroCol("脂肪", summary.fat, target?.fat, "g")
                }
                if let t = target {
                    HStack {
                        Text("热量 \(Fmt.int(summary.kcal)) / \(Fmt.int(t.kcal)) kcal")
                            .font(Theme.Font.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text("目标按 \(Fmt.int(t.carbs))/\(Fmt.int(t.protein))/\(Fmt.int(t.fat))g")
                            .font(Theme.Font.tiny).foregroundStyle(.tertiary)
                    }
                }
            }

            // 趋势：指标 + 日/周/月/年，和体重、饮水页同一套
            TrendBlock(granularity: $granularity,
                       trend: dietStats.trend(metric, anchor: date, granularity: granularity),
                       color: Theme.Palette.diet,
                       unit: metric.unit,
                       zeroBased: true,
                       picker: AnyView(
                           Picker("", selection: $metric) {
                               ForEach(DietMetric.allCases) { m in
                                   Text(m.name).tag(m)
                               }
                           }
                           .pickerStyle(.menu)
                           .tint(Theme.Palette.diet)
                       ))

            // 三餐
            ForEach(MealSlot.allCases) { slot in
                mealCard(slot)
            }
        }
        .sheet(item: $addingSlot) { slot in
            FoodAddView(date: date, slot: slot)
        }
    }

    private func macroCol(_ label: String, _ value: Double, _ target: Double?, _ unit: String) -> some View {
        let over = target.map { value > $0 * 1.05 } ?? false
        return VStack(alignment: .leading, spacing: 1) {
            Text(label).font(Theme.Font.label).foregroundStyle(Theme.Palette.diet)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(Fmt.g(value))
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(over ? Theme.Palette.warning : .primary)
                if let t = target {
                    Text("/\(Fmt.int(t))").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func mealCard(_ slot: MealSlot) -> some View {
        let items = mealsToday.first(where: { $0.slot == slot })?.items ?? []
        return HealthCard(padding: 0) {
            HStack {
                Text(slot.rawValue).font(Theme.Font.cardTitle)
                Spacer()
                if !items.isEmpty {
                    Text("碳\(Fmt.g(items.reduce(0){$0+$1.carbsG})) · 蛋\(Fmt.g(items.reduce(0){$0+$1.proteinG})) · 脂\(Fmt.g(items.reduce(0){$0+$1.fatG}))")
                        .font(Theme.Font.tiny).foregroundStyle(.secondary)
                }
                Button {
                    addingSlot = slot
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.Palette.diet)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.top, Theme.Space.sm)
            .padding(.bottom, items.isEmpty ? Theme.Space.sm : 4)

            ForEach(items) { item in
                Divider().padding(.horizontal, Theme.Space.md)
                HStack {
                    Text(item.name).font(Theme.Font.body)
                    Spacer()
                    Text("\(Fmt.int(item.kcal)) kcal")
                        .font(Theme.Font.tiny).foregroundStyle(.secondary)
                    Button {
                        repo.delete(item)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.red.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, 10)
            }
        }
    }
}

// MARK: - 添加食物（只关心三餐：默认值 + 最近吃过）

struct FoodAddView: View {
    let date: Date
    let slot: MealSlot

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var carbs = ""
    @State private var protein = ""
    @State private var fat = ""

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    HealthCard(padding: 0) {
                        HStack {
                            TextField("食物名称", text: $name)
                                .font(Theme.Font.body)
                        }
                        .padding(.horizontal, Theme.Space.md).padding(.vertical, 14)
                        Divider().padding(.horizontal, Theme.Space.md)
                        macroRow("碳水", $carbs)
                        Divider().padding(.horizontal, Theme.Space.md)
                        macroRow("蛋白质", $protein)
                        Divider().padding(.horizontal, Theme.Space.md)
                        macroRow("脂肪", $fat)
                    }

                    let recent = repo.recentFoods(limit: 8)
                    if !recent.isEmpty {
                        GroupTitle(title: "最近吃过")
                        HealthCard(padding: 0) {
                            ForEach(Array(recent.enumerated()), id: \.offset) { i, f in
                                if i > 0 { Divider().padding(.horizontal, Theme.Space.md) }
                                Button {
                                    name = f.name
                                    carbs = Fmt.g(f.carbsG)
                                    protein = Fmt.g(f.proteinG)
                                    fat = Fmt.g(f.fatG)
                                } label: {
                                    HStack {
                                        Text(f.name).font(Theme.Font.body).foregroundStyle(.primary)
                                        Spacer()
                                        Text("碳\(Fmt.g(f.carbsG)) 蛋\(Fmt.g(f.proteinG)) 脂\(Fmt.g(f.fatG))")
                                            .font(Theme.Font.tiny).foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, Theme.Space.md).padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, Theme.Space.xs)
            }
            .background(Theme.Palette.background)
            .navigationTitle("添加至\(slot.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") { save() }.fontWeight(.semibold)
                }
            }
        }
    }

    private func macroRow(_ label: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label).font(Theme.Font.body).foregroundStyle(Theme.Palette.diet)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 80)
            Text("g").font(Theme.Font.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, Theme.Space.md).padding(.vertical, 13)
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        let c = Fmt.parse(carbs) ?? 0
        let p = Fmt.parse(protein) ?? 0
        let f = Fmt.parse(fat) ?? 0
        guard !n.isEmpty, c + p + f > 0 else { dismiss(); return }
        let meal = repo.mealFor(on: date, slot: slot)
        repo.addFood(to: meal, name: n, carbs: c, protein: p, fat: f)
        dismiss()
    }
}
