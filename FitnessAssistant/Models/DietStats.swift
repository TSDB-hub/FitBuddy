import Foundation

// ============================================================
//  饮食统计 — 指标取值与四档趋势
//  饮食页、日历趋势页共用这一份，别各写一遍
// ============================================================

enum DietMetric: Int, CaseIterable, Identifiable {
    case carbs, protein, fat, kcal

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .carbs: return "碳水"
        case .protein: return "蛋白质"
        case .fat: return "脂肪"
        case .kcal: return "热量"
        }
    }

    var unit: String { self == .kcal ? "kcal" : "g" }
}

struct DietStats {
    let meals: [Meal]

    func value(_ metric: DietMetric, in meal: Meal) -> Double {
        switch metric {
        case .carbs: return meal.carbs
        case .protein: return meal.protein
        case .fat: return meal.fat
        case .kcal: return meal.kcal
        }
    }

    /// 当天合计；一整天没有任何食物条目时返回 nil（趋势图按 0 处理，平均不统计）
    func dayTotal(_ metric: DietMetric, on date: Date) -> Double? {
        let dayMeals = meals.filter { DayKey.isSameDay($0.date, date) }
        guard dayMeals.contains(where: { !$0.items.isEmpty }) else { return nil }
        return dayMeals.reduce(0) { $0 + value(metric, in: $1) }
    }

    /// 四档趋势；日视图按餐次拆开
    func trend(_ metric: DietMetric, anchor: Date, granularity: TrendGranularity) -> TrendData {
        if granularity == .day {
            let dayMeals = meals.filter { DayKey.isSameDay($0.date, anchor) }
            let values = MealSlot.allCases.map { slot in
                dayMeals.first { $0.slot == slot }.map { value(metric, in: $0) } ?? 0
            }
            return TrendData(values: values,
                             labels: MealSlot.allCases.map(\.rawValue),
                             rangeText: Fmt.fullDate(anchor))
        }
        return TrendData(anchor: anchor, granularity: granularity) { dayTotal(metric, on: $0) }
    }
}

// MARK: - 趋势页可选指标

/// 日历「趋势」里的指标：体重、饮水排前面，后面是饮食四项
enum TrendMetric: Int, CaseIterable, Identifiable {
    case weight, water, carbs, protein, fat, kcal

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .weight: return "体重"
        case .water: return "饮水"
        case .carbs: return "碳水"
        case .protein: return "蛋白质"
        case .fat: return "脂肪"
        case .kcal: return "热量"
        }
    }

    var dietMetric: DietMetric? {
        switch self {
        case .carbs: return .carbs
        case .protein: return .protein
        case .fat: return .fat
        case .kcal: return .kcal
        default: return nil
        }
    }

    func unit(_ weightUnit: WeightUnit) -> String {
        switch self {
        case .carbs, .protein, .fat: return "g"
        case .kcal: return "kcal"
        case .water: return "L"
        case .weight: return weightUnit.rawValue
        }
    }
}
