import SwiftUI
import SwiftData

struct NutritionPlanView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var editing: NutritionPlan?
    @State private var showNew = false

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        GroupTitle(title: "当前生效")
                        if let p = repo.nutritionPlan(on: .now) {
                            planCard(p, active: true)
                        } else {
                            HealthCard {
                                EmptyHint(title: "没有生效中的饮食计划",
                                          action: "新建一个，如「减脂期」")
                            }
                        }
                    }

                    GroupTitle(title: "历史计划")
                    let all = repo.allNutritionPlans()
                    if all.isEmpty {
                        Text("暂无历史").font(Theme.Font.caption).foregroundStyle(.secondary)
                            .padding(.leading, Theme.Space.xxs)
                    } else {
                        ForEach(all) { p in
                            planCard(p, active: false)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, Theme.Space.xs)
            }
            .background(Theme.Palette.background)
            .navigationTitle("饮食计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Button { editing = nil; showNew = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showNew) {
                NutritionPlanEditor(plan: nil) { dismiss() }
            }
            .sheet(item: $editing) { p in
                NutritionPlanEditor(plan: p) { }
            }
        }
    }

    private func planCard(_ p: NutritionPlan, active: Bool) -> some View {
        HealthCard {
            HStack {
                Image(systemName: "chart.pie.fill").foregroundStyle(Theme.Palette.diet)
                Text(p.name).font(Theme.Font.cardTitle)
                Spacer()
                Text(active ? "生效中" : rangeText(p))
                    .font(Theme.Font.tiny)
                    .foregroundStyle(active ? Theme.Palette.diet : .secondary)
            }
            HStack(spacing: 0) {
                MetricColumn(label: "碳水", value: Fmt.g(p.carbPerKg), unit: "g/kg",
                             color: Theme.Palette.diet)
                MetricColumn(label: "蛋白质", value: Fmt.g(p.proteinPerKg), unit: "g/kg",
                             color: Theme.Palette.diet)
                MetricColumn(label: "脂肪", value: Fmt.g(p.fatPerKg), unit: "g/kg",
                             color: Theme.Palette.diet)
            }
            HStack {
                Text("饮水 \(Fmt.g(p.waterPerKg)) ml/kg · \(p.useMacroKcal ? "热量由宏量推算" : "热量 \(Fmt.int(p.kcalTarget)) kcal")")
                    .font(Theme.Font.tiny).foregroundStyle(.secondary)
                Spacer()
            }
            if let t = currentTarget(p) {
                Text("按当前体重：碳 \(Fmt.g(t.carbs))g · 蛋 \(Fmt.g(t.protein))g · 脂 \(Fmt.g(t.fat))g · 水 \(Fmt.water(Int(t.waterML)))L")
                    .font(Theme.Font.tiny).foregroundStyle(Theme.Palette.diet)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { editing = p }
    }

    private func currentTarget(_ p: NutritionPlan) -> MacroTarget? {
        guard let kg = repo.latestWeightKg(onOrBefore: .now), kg > 0 else { return nil }
        return p.targets(weightKg: kg)
    }

    private func rangeText(_ p: NutritionPlan) -> String {
        if let e = p.endDate { return "\(Fmt.date(p.startDate))–\(Fmt.date(e))" }
        return Fmt.date(p.startDate)
    }
}

struct NutritionPlanEditor: View {
    let plan: NutritionPlan?
    var onSaved: () -> Void

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var carb = 2.5
    @State private var protein = 2.0
    @State private var fat = 0.9
    @State private var water = 35.0
    @State private var useMacro = true
    @State private var kcal = 1800.0
    @State private var loaded = false

    private var repo: Repository { Repository(context: ctx) }
    private var kg: Double { repo.latestWeightKg(onOrBefore: .now) ?? 0 }

    var body: some View {
        EntryShell(icon: "chart.pie.fill",
                   title: plan == nil ? "新建饮食计划" : "编辑计划",
                   color: Theme.Palette.diet,
                   onCancel: { dismiss() },
                   onSave: { save() }) {
            HealthCard(padding: 0) {
                FormRow(label: "名称") {
                    TextField("如 减脂期", text: $name)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 160)
                }
            }

            HealthCard(padding: 0) {
                ratioRow("碳水", value: $carb)
                Divider().padding(.horizontal, Theme.Space.md)
                ratioRow("蛋白质", value: $protein)
                Divider().padding(.horizontal, Theme.Space.md)
                ratioRow("脂肪", value: $fat)
                Divider().padding(.horizontal, Theme.Space.md)
                ratioRow("饮水", value: $water, unit: "ml/kg")
            }

            HealthCard(padding: 0) {
                FormRow(label: "热量由宏量推算") {
                    Toggle("", isOn: $useMacro).labelsHidden()
                }
                if !useMacro {
                    Divider().padding(.horizontal, Theme.Space.md)
                    FormRow(label: "每日热量") {
                        HStack {
                            NumberTextField(value: $kcal, keyboard: .numberPad,
                                            font: .system(size: 17), width: 80)
                            Text("kcal").font(Theme.Font.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if kg > 0 {
                let c = carb * kg, p = protein * kg, f = fat * kg
                let k = useMacro ? c * 4 + p * 4 + f * 9 : kcal
                VStack(alignment: .leading, spacing: 4) {
                    Text("按体重 \(Fmt.g(kg))kg 计算").font(Theme.Font.caption).foregroundStyle(.secondary)
                    Text("碳水 \(Fmt.g(c))g · 蛋白质 \(Fmt.g(p))g · 脂肪 \(Fmt.g(f))g · 热量 \(Fmt.int(k))kcal")
                        .font(Theme.Font.caption.weight(.medium)).foregroundStyle(Theme.Palette.diet)
                    Text("饮水 \(Fmt.water(Int(water * kg)))L")
                        .font(Theme.Font.caption).foregroundStyle(Theme.Palette.water)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear(perform: load)
    }

    private func ratioRow(_ label: String, value: Binding<Double>, unit: String = "g/kg") -> some View {
        HStack {
            Text(label).font(Theme.Font.body)
            Spacer()
            NumberTextField(value: value, width: 70)
            Text(unit).font(Theme.Font.caption).foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 13)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let p = plan {
            name = p.name
            carb = p.carbPerKg
            protein = p.proteinPerKg
            fat = p.fatPerKg
            water = p.waterPerKg
            useMacro = p.useMacroKcal
            kcal = p.kcalTarget > 0 ? p.kcalTarget : 1800
        } else {
            name = "减脂期"
        }
    }

    private func save() {
        if let p = plan {
            p.name = name
            p.carbPerKg = carb
            p.proteinPerKg = protein
            p.fatPerKg = fat
            p.waterPerKg = water
            p.useMacroKcal = useMacro
            p.kcalTarget = kcal
        } else {
            // 结束当前生效区间，开新区间
            let active = repo.allNutritionPlans().filter { $0.endDate == nil }
            for a in active {
                a.endDate = DayKey.calendar.date(byAdding: .day, value: -1, to: DayKey.normalize(.now))
            }
            let p = NutritionPlan(name: name,
                                  startDate: .now,
                                  carbPerKg: carb, proteinPerKg: protein, fatPerKg: fat,
                                  waterPerKg: water, useMacroKcal: useMacro, kcalTarget: kcal)
            ctx.insert(p)
        }
        repo.save()
        NotificationScheduler.reschedule(context: ctx)
        onSaved()
        dismiss()
    }
}
