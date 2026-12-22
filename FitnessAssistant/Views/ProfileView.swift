import SwiftUI
import SwiftData

// ============================================================
//  ProfileView — 个人（计划 + 设置 + 数据）
// ============================================================

struct ProfileView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var settingsList: [AppSettings]

    @Query(sort: \GoalGroup.order) private var goalGroups: [GoalGroup]
    @State private var showTrainingPlan = false
    @State private var showGoals = false
    @State private var showNutritionPlan = false
    @State private var showNotify = false
    @State private var showUnits = false
    @State private var showBodyFields = false
    @State private var showExport = false
    @State private var showImportPicker = false
    @State private var showImportResult = false
    @State private var importReady = false
    @State private var importTitle = ""
    @State private var importMessage = ""

    private var repo: Repository { Repository(context: ctx) }
    private var settings: AppSettings? { settingsList.first }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                Text("个人").font(Theme.Font.pageTitle)

                GroupTitle(title: "计划").padding(.top, 4)
                HealthCard(padding: 0) {
                    Button { showGoals = true } label: {
                        SettingRow(icon: "target", color: Theme.Palette.plan,
                                   title: "训练目标", detail: goalDetail)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 56)
                    Button { showTrainingPlan = true } label: {
                        SettingRow(icon: "dumbbell.fill", color: Theme.Palette.workout,
                                   title: "训练计划", detail: planDetail)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 56)
                    Button { showNutritionPlan = true } label: {
                        SettingRow(icon: "chart.pie.fill", color: Theme.Palette.diet,
                                   title: "饮食计划", detail: nutritionDetail)
                    }
                    .buttonStyle(.plain)
                }

                GroupTitle(title: "设置")
                HealthCard(padding: 0) {
                    Button { showNotify = true } label: {
                        SettingRow(icon: "bell.fill", color: Theme.Palette.over,
                                   title: "提醒", detail: notifyDetail)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 56)
                    unitRow
                    Divider().padding(.leading, 56)
                    Button { showBodyFields = true } label: {
                        SettingRow(icon: "figure", color: Theme.Palette.body,
                                   title: "身体数据", detail: (settings?.bodyFields ?? []).joined(separator: " "))
                    }
                    .buttonStyle(.plain)
                }

                GroupTitle(title: "数据")
                HealthCard(padding: 0) {
                    Button { showExport = true } label: {
                        SettingRow(icon: "square.and.arrow.up", color: Theme.Palette.water,
                                   title: "导出数据", detail: "CSV")
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 56)
                    Button { showImportPicker = true } label: {
                        SettingRow(icon: "square.and.arrow.down", color: Theme.Palette.plan,
                                   title: "导入备份", detail: "从备份文件恢复")
                    }
                    .buttonStyle(.plain)
                }

            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.top, Theme.Space.xs)
            .padding(.bottom, 130)
        }
        .background(Theme.Palette.background)
        .task {
            #if DEBUG
            // 调试辅助：-goals 直接打开训练目标页
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-plan") { showTrainingPlan = true }
            if args.contains("-goals") { showGoals = true }
            #endif
        }
        .sheet(isPresented: $showTrainingPlan) { TrainingPlanView() }
        .sheet(isPresented: $showGoals) { TrainingGoalView() }
        .sheet(isPresented: $showNutritionPlan) { NutritionPlanView() }
        .sheet(isPresented: $showNotify) { NotifySettingsView() }
        .sheet(isPresented: $showUnits) { UnitSettingsView() }
        .sheet(isPresented: $showBodyFields) { BodyFieldsView() }
        .sheet(isPresented: $showExport) { ExportView() }
        .fileImporter(isPresented: $showImportPicker,
                      allowedContentTypes: [.json, .data],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    try BackupImport.stage(from: url)
                    importTitle = "备份已就绪"
                    importMessage = "点击“好”关闭 App，重新打开后会自动导入备份并恢复数据。"
                    importReady = true
                } catch {
                    importTitle = "导入失败"
                    importMessage = error.localizedDescription
                    importReady = false
                }
            case .failure(let error):
                importTitle = "导入失败"
                importMessage = error.localizedDescription
                importReady = false
            }
            showImportResult = true
        }
        .alert(importTitle, isPresented: $showImportResult) {
            Button("好") {
                if importReady { exit(0) }
            }
        } message: {
            Text(importMessage)
        }
    }

    /// 单位：在列表行内直接切换，不新开页面
    private var unitRow: some View {
        HStack(spacing: Theme.Space.sm) {
            Image(systemName: "ruler")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Theme.Palette.weight, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text("体重单位").font(Theme.Font.body)
            Spacer()
            Picker("", selection: Binding(
                get: { settings?.weightUnit ?? .jin },
                set: { u in
                    settings?.weightUnit = u
                    repo.save()
                }
            )) {
                ForEach(WeightUnit.allCases, id: \.self) { u in
                    Text(u.rawValue).tag(u)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 130)
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 9)
    }

    /// 分化数 = 连续训练天数（练N休1 → N 分化）
    private var planDetail: String {
        guard let p = repo.activePlan() else { return "未创建" }
        guard !p.order.isEmpty else { return "未设置顺序" }
        return "\(chineseNumber(p.trainDays))分化训练"
    }

    private var goalDetail: String {
        guard !goalGroups.isEmpty else { return "未设置" }
        let count = goalGroups.reduce(0) { $0 + $1.goals.count }
        return "\(goalGroups.count) 个板块 · \(count) 个目标"
    }

    private func chineseNumber(_ n: Int) -> String {
        let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        return n >= 0 && n <= 10 ? digits[n] : "\(n)"
    }

    private var nutritionDetail: String {
        guard let p = repo.nutritionPlan(on: .now) else { return "未设置" }
        return p.name
    }

    private var notifyDetail: String {
        guard let s = settings else { return "—" }
        if !s.notifyEnabled { return "已关闭" }
        return String(format: "每晚 %02d:%02d", s.notifyHour, s.notifyMinute)
    }
}
