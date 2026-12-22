import Foundation
import SwiftData

// ============================================================
//  数据模型
//  设计原则：
//  1. 所有实体以「日」为索引轴（训练/体重/饮食/饮水都在某一天）
//  2. 计划是模板，日志是事实（计划可预填，但日志单独存在）
//  3. 目标值（碳/蛋/脂/水）按「倍数 × 当日体重」实时计算，不落库
//  4. 单位：内部一律 kg，展示按设置换算（1 kg = 2 斤）
// ============================================================

// MARK: - 单位

enum WeightUnit: String, Codable, CaseIterable {
    case jin = "斤"
    case kg = "kg"

    /// 从 kg 转成显示值
    func display(_ kg: Double) -> Double { self == .jin ? kg * 2 : kg }
    /// 从显示值转回 kg
    func toKg(_ value: Double) -> Double { self == .jin ? value / 2 : value }
    /// 显示：整数不带小数点，有小数时保留 1~2 位
    func format(_ kg: Double) -> String {
        let v = display(kg)
        if v == v.rounded() { return String(format: "%.0f", v) }
        if (v * 10).rounded() == v * 10 { return String(format: "%.1f", v) }
        return String(format: "%.2f", v)
    }
}

// MARK: - 日期归一化

enum DayKey {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 1  // 周日
        return c
    }()

    static func normalize(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func startOfWeek(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? normalize(date)
    }

    static func startOfMonth(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? normalize(date)
    }

    static func startOfYear(_ date: Date) -> Date {
        calendar.dateInterval(of: .year, for: date)?.start ?? normalize(date)
    }

    static func isSameDay(_ a: Date, _ b: Date) -> Bool {
        calendar.isDate(a, inSameDayAs: b)
    }
}

// MARK: - 训练日志

/// 一次训练（同日可多次）
@Model
final class WorkoutSession {
    var date: Date
    /// 分化块名（"背+二头" 等），留空表示自由训练
    var blockName: String
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \ExerciseEntry.session)
    var exercises: [ExerciseEntry] = []

    init(date: Date, blockName: String = "") {
        self.date = DayKey.normalize(date)
        self.blockName = blockName
        self.createdAt = .now
    }

    var sortedExercises: [ExerciseEntry] {
        exercises.sorted { $0.order < $1.order }
    }

    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
}

/// 一个动作（含多组）
@Model
final class ExerciseEntry {
    var name: String
    /// 可选器械标签
    var equipment: String
    var order: Int
    /// 是否为有氧条目（用 minutes 记录时长，不记重量）
    var isCardio: Bool = false
    /// 有氧时长（分钟）
    var minutes: Int = 0
    var session: WorkoutSession?

    @Relationship(deleteRule: .cascade, inverse: \SetEntry.exercise)
    var sets: [SetEntry] = []

    init(name: String, equipment: String = "", order: Int = 0) {
        self.name = name
        self.equipment = equipment
        self.isCardio = false
        self.minutes = 0
        self.order = order
    }

    var sortedSets: [SetEntry] {
        sets.sorted { $0.order < $1.order }
    }

    /// 摘要文本："5×7 自重" / "1×12 60kg + 1×12 65kg" / "4×15 10kg + 4×15 5kg"
    /// 先按重量归并（不同重量分开），组内再按次数归并成 n×m
    var summary: String {
        if isCardio { return minutes > 0 ? "\(minutes) 分钟" : "有氧" }
        let s = sortedSets
        guard !s.isEmpty else { return "—" }

        var weightGroups: [(key: String, sets: [SetEntry])] = []
        for set in s {
            if let i = weightGroups.firstIndex(where: { $0.key == set.weightKey }) {
                weightGroups[i].sets.append(set)
            } else {
                weightGroups.append((set.weightKey, [set]))
            }
        }

        return weightGroups
            .map { group in
                var repGroups: [(key: String, count: Int, sample: SetEntry)] = []
                for set in group.sets {
                    if let i = repGroups.firstIndex(where: { $0.key == set.repsKey }) {
                        repGroups[i].count += 1
                    } else {
                        repGroups.append((set.repsKey, 1, set))
                    }
                }
                return repGroups
                    .map { "\($0.count)×\($0.sample.quantityText)\($0.sample.weightSuffix)" }
                    .joined(separator: " + ")
            }
            .joined(separator: " + ")
    }
}

/// 一组数据
@Model
final class SetEntry {
    var order: Int
    /// 次数
    var reps: Int
    /// 旧版计时组秒数，仅兼容历史数据（0 = 非计时）
    var seconds: Int
    /// 重量档位（kg），空数组 = 自重；旧数据可能有多档，显示只取第一档
    var weightTiers: [Double]
    /// 旧版"左右各"标记，仅兼容历史数据
    var eachSide: Bool
    var exercise: ExerciseEntry?

    init(reps: Int, seconds: Int = 0, weightTiers: [Double] = [],
         eachSide: Bool = false, order: Int = 0) {
        self.reps = reps
        self.seconds = seconds
        self.weightTiers = weightTiers
        self.eachSide = eachSide
        self.order = order
    }

    /// 单组摘要："12 60kg" / "12 自重"
    var summarySignature: String {
        quantityText + weightSuffix
    }

    /// 本组重量（kg），nil 表示自重
    var weight: Double? {
        weightTiers.first.flatMap { $0 > 0 ? $0 : nil }
    }

    /// 重量归并键：相同重量归到一起
    var weightKey: String {
        weight.map(fmt) ?? "bw"
    }

    /// 次数归并键
    var repsKey: String { "\(reps)" }

    /// 数量文本
    var quantityText: String { "\(reps)" }

    /// 重量后缀：" 60kg" / " 自重"
    var weightSuffix: String {
        weight.map { " \(fmt($0))kg" } ?? " 自重"
    }

    private func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
}

// MARK: - 身体

/// 每日体重（内部 kg）
@Model
final class WeightEntry {
    @Attribute(.unique) var date: Date
    var weightKg: Double

    init(date: Date, weightKg: Double) {
        self.date = DayKey.normalize(date)
        self.weightKg = weightKg
    }
}

/// 每周三围（字段可变，用 JSON 存）
@Model
final class BodyMeasurement {
    /// 对齐到周一
    @Attribute(.unique) var weekStart: Date
    /// {"胸围": 49.0, "腰围": 41.0, "臂围": 18.0}（内部 cm）
    var fieldsJSON: String

    init(weekStart: Date, fields: [String: Double] = [:]) {
        self.weekStart = DayKey.startOfWeek(weekStart)
        self.fieldsJSON = BodyMeasurement.encode(fields)
    }

    var fields: [String: Double] {
        get { BodyMeasurement.decode(fieldsJSON) }
        set { fieldsJSON = BodyMeasurement.encode(newValue) }
    }

    static func encode(_ d: [String: Double]) -> String {
        let data = (try? JSONEncoder().encode(d)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    static func decode(_ s: String) -> [String: Double] {
        guard let data = s.data(using: .utf8),
              let d = try? JSONDecoder().decode([String: Double].self, from: data) else { return [:] }
        return d
    }
}

// MARK: - 饮食

enum MealSlot: String, Codable, CaseIterable, Identifiable {
    case breakfast = "早餐"
    case lunch = "午餐"
    case dinner = "晚餐"
    case snack = "加餐"
    var id: String { rawValue }
}

/// 一餐
@Model
final class Meal {
    var date: Date
    var slotRaw: String

    @Relationship(deleteRule: .cascade, inverse: \FoodItem.meal)
    var items: [FoodItem] = []

    init(date: Date, slot: MealSlot) {
        self.date = DayKey.normalize(date)
        self.slotRaw = slot.rawValue
    }

    var carbs: Double { items.reduce(0) { $0 + $1.carbsG } }
    var protein: Double { items.reduce(0) { $0 + $1.proteinG } }
    var fat: Double { items.reduce(0) { $0 + $1.fatG } }
    var kcal: Double { carbs * 4 + protein * 4 + fat * 9 }
}

extension Meal {
    /// 餐次（由 slotRaw 派生，放在扩展里避免与 @Model 宏冲突）
    var slot: MealSlot {
        get { MealSlot(rawValue: slotRaw) ?? .breakfast }
        set { slotRaw = newValue.rawValue }
    }
}

/// 食物条目（碳/蛋/脂 手填）
@Model
final class FoodItem {
    var name: String
    var carbsG: Double
    var proteinG: Double
    var fatG: Double
    var createdAt: Date
    var meal: Meal?

    init(name: String, carbsG: Double, proteinG: Double, fatG: Double) {
        self.name = name
        self.carbsG = carbsG
        self.proteinG = proteinG
        self.fatG = fatG
        self.createdAt = .now
    }

    var kcal: Double { carbsG * 4 + proteinG * 4 + fatG * 9 }
}

// MARK: - 饮水

/// 每日饮水（内部 ml）
@Model
final class WaterLog {
    @Attribute(.unique) var date: Date
    var totalML: Int

    init(date: Date, totalML: Int = 0) {
        self.date = DayKey.normalize(date)
        self.totalML = totalML
    }
}

// MARK: - 训练计划

/// 训练计划（练N休1 的循环序列，不绑定星期）
@Model
final class TrainingPlan {
    var name: String
    var isActive: Bool
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \PlanBlock.plan)
    var blocks: [PlanBlock] = []

    /// 训练顺序：分化块名的有序数组，如 ["臀腿","胸+三头","背+二头","肩"]
    var orderJSON: String = "[]"
    /// 循环锚点日（从这里开始推算）
    /// 默认值必须给：SwiftData 轻量迁移要求新增必填属性有默认值
    var anchorDate: Date = Date(timeIntervalSince1970: 0)

    init(name: String = "我的训练计划",
         order: [String] = [],
         anchorDate: Date = .now) {
        self.name = name
        self.isActive = true
        self.createdAt = .now
        self.orderJSON = TrainingPlan.encode(order)
        self.anchorDate = DayKey.normalize(anchorDate)
    }

    var order: [String] {
        get { TrainingPlan.decode(orderJSON) }
        set { orderJSON = TrainingPlan.encode(newValue) }
    }

    /// 连续训练天数 = 训练顺序里的块数（练 N 天，休 1 天）
    var trainDays: Int { max(1, order.count) }

    func block(named n: String) -> PlanBlock? { blocks.first { $0.name == n } }

    static func encode(_ a: [String]) -> String {
        (try? String(data: JSONEncoder().encode(a), encoding: .utf8)) ?? "[]"
    }
    static func decode(_ s: String) -> [String] {
        guard let d = s.data(using: .utf8),
              let a = try? JSONDecoder().decode([String].self, from: d) else { return [] }
        return a
    }
}

/// 手动休息日标记（会顺延训练序列）
@Model
final class RestDayOverride {
    @Attribute(.unique) var date: Date
    /// 补记休息日时，当时本应练的分化块（循环休息日补记为已发生的事实）
    var blockName: String = ""
    var createdAt: Date? = nil

    init(date: Date) { self.date = DayKey.normalize(date) }
}

/// 分化块（"胸+三头"）
@Model
final class PlanBlock {
    var name: String
    var order: Int
    var plan: TrainingPlan?

    @Relationship(deleteRule: .cascade, inverse: \PlanExercise.block)
    var exercises: [PlanExercise] = []

    init(name: String, order: Int = 0) {
        self.name = name
        self.order = order
    }

    var sortedExercises: [PlanExercise] {
        exercises.sorted { $0.order < $1.order }
    }
}

/// 计划中的动作（目标值）
@Model
final class PlanExercise {
    var name: String
    var targetSets: Int
    var targetReps: Int
    var targetWeightKg: Double
    var order: Int
    var block: PlanBlock?

    init(name: String, targetSets: Int, targetReps: Int,
         targetWeightKg: Double = 0, order: Int = 0) {
        self.name = name
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.targetWeightKg = targetWeightKg
        self.order = order
    }
}

// MARK: - 训练目标

/// 目标板块（胸 / 背 / 臀腿 / 肩 / 手臂 / 腹…），可自由增删
@Model
final class GoalGroup {
    var name: String = ""
    var order: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \GoalItem.group)
    var goals: [GoalItem] = []

    init(name: String, order: Int = 0) {
        self.name = name
        self.order = order
    }

    var sortedGoals: [GoalItem] { goals.sorted { $0.order < $1.order } }
}

/// 一条训练目标：某个动作达到目标重量
@Model
final class GoalItem {
    var name: String = ""
    /// 0 = 不限重量（只记动作名）
    var targetWeightKg: Double = 0
    var order: Int = 0
    var group: GoalGroup?

    init(name: String, targetWeightKg: Double = 0, order: Int = 0) {
        self.name = name
        self.targetWeightKg = targetWeightKg
        self.order = order
    }
}

// MARK: - 饮食计划

/// 饮食阶段计划：倍数 × 当日体重 = 目标
@Model
final class NutritionPlan {
    var name: String
    var startDate: Date
    /// nil = 仍在生效
    var endDate: Date?

    var carbPerKg: Double
    var proteinPerKg: Double
    var fatPerKg: Double
    /// 饮水目标 ml/kg
    var waterPerKg: Double

    /// 热量模式：true = 由宏量推算；false = 使用 kcalTarget
    var useMacroKcal: Bool
    var kcalTarget: Double

    var createdAt: Date

    init(name: String, startDate: Date, endDate: Date? = nil,
         carbPerKg: Double, proteinPerKg: Double, fatPerKg: Double,
         waterPerKg: Double = 35, useMacroKcal: Bool = true, kcalTarget: Double = 0) {
        self.name = name
        self.startDate = DayKey.normalize(startDate)
        self.endDate = endDate.map(DayKey.normalize)
        self.carbPerKg = carbPerKg
        self.proteinPerKg = proteinPerKg
        self.fatPerKg = fatPerKg
        self.waterPerKg = waterPerKg
        self.useMacroKcal = useMacroKcal
        self.kcalTarget = kcalTarget
        self.createdAt = .now
    }

    func covers(_ date: Date) -> Bool {
        let d = DayKey.normalize(date)
        if d < startDate { return false }
        if let e = endDate, d > e { return false }
        return true
    }

    /// 按给定体重的当日目标
    func targets(weightKg: Double) -> MacroTarget {
        let c = carbPerKg * weightKg
        let p = proteinPerKg * weightKg
        let f = fatPerKg * weightKg
        let kcal = useMacroKcal ? (c * 4 + p * 4 + f * 9) : kcalTarget
        let water = waterPerKg * weightKg
        return MacroTarget(carbs: c, protein: p, fat: f, kcal: kcal, waterML: water)
    }
}

struct MacroTarget {
    var carbs: Double
    var protein: Double
    var fat: Double
    var kcal: Double
    var waterML: Double
}

// MARK: - 设置

@Model
final class AppSettings {
    var weightUnitRaw: String
    /// 三围字段名（顺序即展示顺序）
    var bodyFieldsJSON: String
    /// 通知开关
    var notifyEnabled: Bool
    /// 通知时间（当天秒数）
    var notifyHour: Int
    var notifyMinute: Int
    /// 身高（cm），0 = 未设
    var heightCm: Double = 0
    /// 训练目标板块是否已导入过默认值（避免删光后又被补回来）
    var goalsSeeded: Bool = false

    static let singletonID = "settings"

    init() {
        self.weightUnitRaw = WeightUnit.jin.rawValue
        self.bodyFieldsJSON = AppSettings.encode(["胸围", "腰围", "臂围"])
        self.notifyEnabled = true
        self.notifyHour = 21
        self.notifyMinute = 0
        self.heightCm = 0
    }

    var weightUnit: WeightUnit {
        get { WeightUnit(rawValue: weightUnitRaw) ?? .jin }
        set { weightUnitRaw = newValue.rawValue }
    }

    var bodyFields: [String] {
        get { AppSettings.decode(bodyFieldsJSON) }
        set { bodyFieldsJSON = AppSettings.encode(newValue) }
    }

    static func encode(_ a: [String]) -> String {
        (try? String(data: JSONEncoder().encode(a), encoding: .utf8)) ?? "[]"
    }
    static func decode(_ s: String) -> [String] {
        guard let d = s.data(using: .utf8),
              let a = try? JSONDecoder().decode([String].self, from: d) else { return [] }
        return a
    }
}

// MARK: - Schema

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        WorkoutSession.self, ExerciseEntry.self, SetEntry.self,
        WeightEntry.self, BodyMeasurement.self,
        Meal.self, FoodItem.self, WaterLog.self,
        TrainingPlan.self, PlanBlock.self, PlanExercise.self, RestDayOverride.self,
        GoalGroup.self, GoalItem.self,
        NutritionPlan.self, AppSettings.self,
    ]

    static var schema: Schema { Schema(models) }
}