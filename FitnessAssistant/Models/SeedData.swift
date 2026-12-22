import Foundation
import SwiftData

// ============================================================
//  SeedData — 首次启动导入的示例训练计划与默认饮食计划
//  仅用于演示，用户可自行修改或删除
// ============================================================

@MainActor
enum SeedData {

    /// 训练目标的默认板块
    static let defaultGoalGroups = ["胸", "背", "臀腿", "肩", "手臂", "腹"]

    static func seedIfNeeded(context: ModelContext) {
        seedGoalsIfNeeded(context: context)
        let fd = FetchDescriptor<TrainingPlan>()
        let plans = (try? context.fetch(fd)) ?? []
        guard plans.isEmpty else {
            // 老数据迁移：补上循环参数（顺序/天数/锚点）
            migrateLegacyPlans(plans, context: context)
            return
        }
        seed(context: context)
    }

    /// 首次导入训练目标的默认板块（只在第一次导入，之后由用户自己增删）
    static func seedGoalsIfNeeded(context: ModelContext) {
        let sfd = FetchDescriptor<AppSettings>()
        let settings: AppSettings
        if let existing = (try? context.fetch(sfd))?.first {
            settings = existing
        } else {
            settings = AppSettings()
            context.insert(settings)
        }
        guard !settings.goalsSeeded else { return }
        settings.goalsSeeded = true
        if ((try? context.fetchCount(FetchDescriptor<GoalGroup>())) ?? 0) == 0 {
            for (i, name) in defaultGoalGroups.enumerated() {
                context.insert(GoalGroup(name: name, order: i))
            }
        }
        do { try context.save() } catch { print("[SeedData] seed goals failed:", error) }
    }

    /// 把旧版「周排期」计划升级为「练N休1 循环」计划
    private static func migrateLegacyPlans(_ plans: [TrainingPlan], context: ModelContext) {
        var changed = false
        for plan in plans where plan.order.isEmpty {
            plan.order = plan.blocks
                .sorted { $0.order < $1.order }
                .map(\.name)
            if plan.anchorDate.timeIntervalSince1970 < 1_700_000_000 {
                plan.anchorDate = DayKey.normalize(.now)
            }
            changed = true
        }
        // 确保设置对象存在
        let sfd = FetchDescriptor<AppSettings>()
        if ((try? context.fetchCount(sfd)) ?? 0) == 0 {
            context.insert(AppSettings())
            changed = true
        }
        if changed {
            do { try context.save() }
            catch { print("[SeedData] migrate failed:", error) }
        }
    }

    /// 强制重新导入（设置页用）
    static func seed(context: ModelContext) {
        // —— 示例训练计划 ——
        let plan = TrainingPlan(name: "示例训练计划")
        context.insert(plan)

        let defs: [(String, [(String, Int, Int, Double)])] = [
            ("胸", [
                ("卧推", 4, 10, 30),
                ("上斜卧推", 3, 12, 20),
                ("夹胸", 3, 12, 10),
            ]),
            ("背", [
                ("高位下拉", 4, 12, 30),
                ("划船", 4, 12, 25),
            ]),
            ("肩", [
                ("推肩", 4, 10, 10),
                ("侧平举", 3, 12, 5),
            ]),
            ("腿", [
                ("深蹲", 4, 10, 40),
                ("腿举", 4, 12, 50),
            ]),
            ("腹", [
                ("卷腹", 3, 15, 0),
            ]),
            ("拉伸", [
                ("平板支撑", 2, 1, 0),
                ("臀桥", 3, 12, 0),
            ]),
        ]

        for (bi, (blockName, exercises)) in defs.enumerated() {
            let block = PlanBlock(name: blockName, order: bi)
            context.insert(block)
            block.plan = plan
            for (ei, e) in exercises.enumerated() {
                let pe = PlanExercise(name: e.0, targetSets: e.1, targetReps: e.2,
                                      targetWeightKg: e.3, order: ei)
                context.insert(pe)
                pe.block = block
            }
        }

        // 训练顺序：示例循环，从今天开始
        plan.order = ["腿", "胸", "背", "肩"]
        plan.anchorDate = DayKey.normalize(.now)

        // —— 默认饮食计划 ——
        let np = NutritionPlan(
            name: "默认计划",
            startDate: DayKey.startOfMonth(.now),
            carbPerKg: 3.0,
            proteinPerKg: 1.8,
            fatPerKg: 0.8,
            waterPerKg: 35
        )
        context.insert(np)

        // 设置
        context.insert(AppSettings())

        do { try context.save() }
        catch { print("[SeedData] save failed:", error) }
    }
}
