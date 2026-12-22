import Foundation

// ============================================================
//  PlanEngine — 练N休1 循环推算
//
//  规则：
//  1. 从锚点日 anchorDate 开始，按 order 顺序逐个训练
//  2. 每连续训练 trainDays 天，插入 1 天循环休息日
//  3. 手动休息日（RestDayOverride）：当天不训练，且序列游标不前进
//     → 自然实现「休息几天就顺延几天」
//  4. 已有训练记录的日子（trainedDays）一律按训练日推进
//     → 休息日照练时，序列正常往后走，不会卡在休息位
//
//  算法：从锚点日逐日推进，维护
//    · cursor   当前该练 order 的第几个（0-based）
//    · streak   本循环已连续训练天数
//    · phase    0 = 训练位，1 = 循环休息位
// ============================================================

struct PlanDay {
    var date: Date
    /// 该日应练的分化块（nil 表示休息）
    var blockName: String?
    /// 休息原因
    var restReason: RestReason?

    var isTraining: Bool { blockName != nil }

    enum RestReason: String {
        case cycle = "循环休息"     // 练满 N 天后的固定休息
        case manual = "手动休息"    // 自己标记的
    }
}

enum PlanEngine {

    /// 推算某一天的计划
    static func day(on date: Date,
                    plan: TrainingPlan,
                    manualRestDays: Set<Date>,
                    trainedDays: Set<Date> = []) -> PlanDay {
        let target = DayKey.normalize(date)
        let anchor = DayKey.normalize(plan.anchorDate)

        guard !plan.order.isEmpty else {
            return PlanDay(date: target, blockName: nil, restReason: nil)
        }

        // 早于锚点：无计划
        if target < anchor {
            return PlanDay(date: target, blockName: nil, restReason: nil)
        }

        let cal = DayKey.calendar
        let n = max(1, plan.trainDays)
        var cursor = 0
        var streak = 0
        var day = anchor
        var result = PlanDay(date: target, blockName: nil, restReason: nil)

        // 从锚点往后走到目标日
        while true {
            let isTrained = trainedDays.contains(day)
            let isManualRest = manualRestDays.contains(day)
            let isCycleRest = (streak >= n)

            if isTrained {
                // 这天已经练了：不管它原来是训练位还是休息位，都算训练日推进
                if isCycleRest { streak = 0 }
                if day == target {
                    return PlanDay(date: day,
                                   blockName: plan.order[cursor % plan.order.count],
                                   restReason: nil)
                }
                cursor += 1
                streak += 1
            } else if isManualRest {
                // 手动休息：不训练，序列不前进，也不重置 streak
                if day == target {
                    return PlanDay(date: day, blockName: nil, restReason: .manual)
                }
            } else if isCycleRest {
                // 循环休息：streak 归零
                if day == target {
                    return PlanDay(date: day, blockName: nil, restReason: .cycle)
                }
                streak = 0
            } else {
                // 训练日
                let name = plan.order[cursor % plan.order.count]
                if day == target {
                    return PlanDay(date: day, blockName: name, restReason: nil)
                }
                cursor += 1
                streak += 1
            }

            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    /// 批量推算一段日期
    static func days(from start: Date,
                     to end: Date,
                     plan: TrainingPlan,
                     manualRestDays: Set<Date>,
                     trainedDays: Set<Date> = []) -> [PlanDay] {
        let cal = DayKey.calendar
        var out: [PlanDay] = []
        var d = DayKey.normalize(start)
        let stop = DayKey.normalize(end)
        while d <= stop {
            out.append(day(on: d, plan: plan, manualRestDays: manualRestDays, trainedDays: trainedDays))
            guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    /// 预测下次会练什么（用于休息日提示）
    static func nextTraining(after date: Date,
                             plan: TrainingPlan,
                             manualRestDays: Set<Date>,
                             trainedDays: Set<Date> = []) -> PlanDay? {
        let cal = DayKey.calendar
        var d = DayKey.normalize(date)
        for _ in 0..<30 {
            guard let next = cal.date(byAdding: .day, value: 1, to: d) else { return nil }
            d = next
            let p = day(on: d, plan: plan, manualRestDays: manualRestDays, trainedDays: trainedDays)
            if p.isTraining { return p }
        }
        return nil
    }
}