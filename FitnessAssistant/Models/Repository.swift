import Foundation
import SwiftData

// ============================================================
//  Repository — 所有读写都走这里，视图不直接拼查询
// ============================================================

@MainActor
final class Repository {
    let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func save() {
        do { try context.save() }
        catch { print("[Repository] save failed:", error) }
    }

    // MARK: - 设置

    func settings() -> AppSettings {
        let fd = FetchDescriptor<AppSettings>()
        if let s = try? context.fetch(fd).first { return s }
        let s = AppSettings()
        context.insert(s)
        save()
        return s
    }

    // MARK: - 训练

    func workouts(on date: Date) -> [WorkoutSession] {
        let d = DayKey.normalize(date)
        let next = DayKey.calendar.date(byAdding: .day, value: 1, to: d) ?? d
        let fd = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.date >= d && $0.date < next },
            sortBy: [SortDescriptor(\.date)]
        )
        return (try? context.fetch(fd)) ?? []
    }

    @discardableResult
    func newWorkout(on date: Date, blockName: String) -> WorkoutSession {
        let w = WorkoutSession(date: date, blockName: blockName)
        context.insert(w)
        save()
        return w
    }

    /// 从计划块预填一次训练
    @discardableResult
    func prefillWorkout(on date: Date, from block: PlanBlock) -> WorkoutSession {
        let w = WorkoutSession(date: date, blockName: block.name)
        context.insert(w)
        for (i, pe) in block.sortedExercises.enumerated() {
            let e = ExerciseEntry(name: pe.name, order: i)
            context.insert(e)
            e.session = w
            for s in 0..<max(1, pe.targetSets) {
                let set = SetEntry(
                    reps: pe.targetReps,
                    weightTiers: pe.targetWeightKg > 0 ? [pe.targetWeightKg] : [],
                    order: s
                )
                context.insert(set)
                set.exercise = e
            }
        }
        save()
        return w
    }

    func delete(_ workout: WorkoutSession) {
        context.delete(workout)
        save()
    }

    // MARK: - 体重

    func weight(on date: Date) -> WeightEntry? {
        let d = DayKey.normalize(date)
        let fd = FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.date == d })
        return try? context.fetch(fd).first
    }

    func upsertWeight(on date: Date, kg: Double) {
        if let w = weight(on: date) { w.weightKg = kg }
        else { context.insert(WeightEntry(date: date, weightKg: kg)) }
        save()
    }

    func recentWeights(limit: Int = 30) -> [WeightEntry] {
        var fd = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        fd.fetchLimit = limit
        return (try? context.fetch(fd)) ?? []
    }

    /// 最近一次已知体重（用于目标计算），无记录返回 nil
    func latestWeightKg(onOrBefore date: Date) -> Double? {
        let d = DayKey.normalize(date)
        let fd = FetchDescriptor<WeightEntry>(
            predicate: #Predicate { $0.date <= d },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        var limited = fd
        limited.fetchLimit = 1
        return (try? context.fetch(limited))?.first?.weightKg
    }

    // MARK: - 三围

    func bodyMeasurement(weekOf date: Date) -> BodyMeasurement? {
        let w = DayKey.startOfWeek(date)
        let fd = FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.weekStart == w })
        return try? context.fetch(fd).first
    }

    @discardableResult
    func upsertBodyMeasurement(weekOf date: Date, fields: [String: Double]) -> BodyMeasurement {
        if let b = bodyMeasurement(weekOf: date) { b.fields = fields; save(); return b }
        let b = BodyMeasurement(weekStart: date, fields: fields)
        context.insert(b); save(); return b
    }

    // MARK: - 饮食

    func meals(on date: Date) -> [Meal] {
        let d = DayKey.normalize(date)
        let next = DayKey.calendar.date(byAdding: .day, value: 1, to: d) ?? d
        let fd = FetchDescriptor<Meal>(predicate: #Predicate { $0.date >= d && $0.date < next })
        let all = (try? context.fetch(fd)) ?? []
        return all.sorted { lhs, rhs in
            let order = MealSlot.allCases.map(\.rawValue)
            return (order.firstIndex(of: lhs.slotRaw) ?? 0) < (order.firstIndex(of: rhs.slotRaw) ?? 0)
        }
    }

    func mealFor(on date: Date, slot: MealSlot) -> Meal {
        if let m = meals(on: date).first(where: { $0.slot == slot }) { return m }
        let m = Meal(date: date, slot: slot)
        context.insert(m)
        save()
        return m
    }

    @discardableResult
    func addFood(to meal: Meal, name: String, carbs: Double, protein: Double, fat: Double) -> FoodItem {
        let f = FoodItem(name: name, carbsG: carbs, proteinG: protein, fatG: fat)
        context.insert(f)
        f.meal = meal
        save()
        return f
    }

    func delete(_ item: FoodItem) {
        context.delete(item)
        save()
    }

    /// 「最近吃过」：按名称聚合，取最新一条的营养值
    func recentFoods(limit: Int = 20) -> [FoodItem] {
        var fd = FetchDescriptor<FoodItem>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        fd.fetchLimit = 200
        let all = (try? context.fetch(fd)) ?? []
        var seen = Set<String>()
        var out: [FoodItem] = []
        for f in all {
            let key = f.name.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            out.append(f)
            if out.count >= limit { break }
        }
        return out
    }

    // MARK: - 饮水

    func water(on date: Date) -> WaterLog {
        let d = DayKey.normalize(date)
        let fd = FetchDescriptor<WaterLog>(predicate: #Predicate { $0.date == d })
        if let w = try? context.fetch(fd).first { return w }
        let w = WaterLog(date: date)
        context.insert(w)
        save()
        return w
    }

    /// 只读查询：没有记录返回 nil，不建行（避免日历/趋势养出一堆 0 ml 空壳）
    func waterIfExists(on date: Date) -> WaterLog? {
        let d = DayKey.normalize(date)
        let fd = FetchDescriptor<WaterLog>(predicate: #Predicate { $0.date == d })
        return try? context.fetch(fd).first
    }

    /// 顺手清掉 0 ml 的空壳记录
    func pruneEmptyWater() {
        let fd = FetchDescriptor<WaterLog>(predicate: #Predicate { $0.totalML <= 0 })
        let empties = (try? context.fetch(fd)) ?? []
        guard !empties.isEmpty else { return }
        for w in empties { context.delete(w) }
        save()
    }

    func addWater(on date: Date, ml: Int) {
        let w = water(on: date)
        w.totalML = max(0, w.totalML + ml)
        save()
    }

    // MARK: - 训练计划

    func activePlan() -> TrainingPlan? {
        let fd = FetchDescriptor<TrainingPlan>(predicate: #Predicate { $0.isActive })
        return try? context.fetch(fd).first
    }

    /// 手动休息日集合
    func manualRestDays() -> Set<Date> {
        let fd = FetchDescriptor<RestDayOverride>()
        let all = (try? context.fetch(fd)) ?? []
        return Set(all.map { DayKey.normalize($0.date) })
    }

    /// 已有训练记录的日子（空壳记录不算训练）
    func trainedDays() -> Set<Date> {
        let fd = FetchDescriptor<WorkoutSession>()
        let all = (try? context.fetch(fd)) ?? []
        return Set(all.filter { !$0.exercises.isEmpty }.map { DayKey.normalize($0.date) })
    }

    func isManualRestDay(_ date: Date) -> Bool {
        manualRestDays().contains(DayKey.normalize(date))
    }

    /// 当天已记录的动作数（用于删除前确认）
    func recordedExerciseCount(on date: Date) -> Int {
        workouts(on: date).reduce(0) { $0 + $1.exercises.count }
    }

    /// 设为休息日：删掉那天已录的训练，序列顺延
    func setRestDay(_ date: Date) {
        let d = DayKey.normalize(date)
        for w in workouts(on: d) { context.delete(w) }
        if !isManualRestDay(d) { context.insert(RestDayOverride(date: d)) }
        save()
        NotificationScheduler.reschedule(context: context)
    }

    /// 取消休息日：恢复练 N 休 1 排期，清掉当天可能存在的占位记录
    func clearRestDay(_ date: Date) {
        let d = DayKey.normalize(date)
        let fd = FetchDescriptor<RestDayOverride>(predicate: #Predicate { $0.date == d })
        if let existing = try? context.fetch(fd).first { context.delete(existing) }
        // 休息日上的空壳/占位记录不算训练
        for w in workouts(on: d) where w.exercises.isEmpty { context.delete(w) }
        save()
        NotificationScheduler.reschedule(context: context)
    }

    /// 切换某天的手动休息标记
    func toggleManualRest(on date: Date) {
        if isManualRestDay(date) { clearRestDay(date) } else { setRestDay(date) }
    }

    /// 推算某天的计划（练N休1 轮转）
    func planDay(for date: Date) -> PlanDay? {
        guard let plan = activePlan() else { return nil }
        return PlanEngine.day(on: date, plan: plan,
                              manualRestDays: manualRestDays(),
                              trainedDays: trainedDays())
    }

    /// 今天该练的分化块（无计划或休息日返回空）
    func todayPlanBlocks(on date: Date) -> [PlanBlock] {
        guard let p = planDay(for: date), let name = p.blockName,
              let plan = activePlan(), let b = plan.block(named: name) else { return [] }
        return [b]
    }

    /// 不占训练日的附属分化块（腹、体态矫正）
    func accessoryBlocks() -> [PlanBlock] {
        guard let plan = activePlan() else { return [] }
        let scheduled = Set(plan.order)
        return plan.blocks
            .filter { !scheduled.contains($0.name) }
            .sorted { $0.order < $1.order }
    }

    // MARK: - 饮食计划

    func nutritionPlan(on date: Date) -> NutritionPlan? {
        let d = DayKey.normalize(date)
        let fd = FetchDescriptor<NutritionPlan>(sortBy: [SortDescriptor(\.startDate, order: .reverse)])
        let all = (try? context.fetch(fd)) ?? []
        return all.first { $0.covers(d) }
    }

    func allNutritionPlans() -> [NutritionPlan] {
        let fd = FetchDescriptor<NutritionPlan>(sortBy: [SortDescriptor(\.startDate, order: .reverse)])
        return (try? context.fetch(fd)) ?? []
    }

    /// 某天的目标（依赖当天或之前的最近体重）
    func targets(on date: Date) -> MacroTarget? {
        guard let plan = nutritionPlan(on: date) else { return nil }
        let kg = latestWeightKg(onOrBefore: date) ?? 0
        guard kg > 0 else { return nil }
        return plan.targets(weightKg: kg)
    }

    // MARK: - 每日汇总

    func daySummary(on date: Date) -> DaySummary {
        let meals = meals(on: date)
        let waterML = waterIfExists(on: date)?.totalML ?? 0
        let wo = workouts(on: date)
        return DaySummary(
            date: DayKey.normalize(date),
            hasWorkout: !wo.isEmpty,
            hasFood: meals.contains { !$0.items.isEmpty },
            hasWeight: weight(on: date) != nil,
            hasBody: bodyMeasurement(weekOf: date) != nil,
            carbs: meals.reduce(0) { $0 + $1.carbs },
            protein: meals.reduce(0) { $0 + $1.protein },
            fat: meals.reduce(0) { $0 + $1.fat },
            waterML: waterML,
            kcal: meals.reduce(0) { $0 + $1.kcal }
        )
    }
}

struct DaySummary {
    var date: Date
    var hasWorkout: Bool
    var hasFood: Bool
    var hasWeight: Bool
    var hasBody: Bool
    var carbs: Double
    var protein: Double
    var fat: Double
    var waterML: Int
    var kcal: Double

    /// 当天还有哪些项没记（用于提醒文案）
    var missingItems: [String] {
        var out: [String] = []
        if !hasWorkout { out.append("训练") }
        if !hasFood { out.append("饮食") }
        if !hasWeight { out.append("体重") }
        if waterML == 0 { out.append("饮水") }
        return out
    }

    var isComplete: Bool { missingItems.isEmpty }
}