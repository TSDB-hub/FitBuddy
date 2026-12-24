import SwiftUI
import SwiftData

// MARK: - 提醒设置

struct NotifySettingsView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var hour = 21
    @State private var minute = 0
    @State private var enabled = true
    @State private var denied = false
    @State private var loaded = false

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("每晚提醒", isOn: $enabled)
                    DatePicker("时间", selection: timeBinding,
                               displayedComponents: .hourAndMinute)
                } footer: {
                    Text("每天只发一条，且只列出当天还没记录的项。全部记录完当天不会提醒。")
                }

                if denied {
                    Section {
                        Button("去系统设置开启通知权限") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                    } footer: {
                        Text("需要通知权限才能发送提醒。")
                    }
                }
            }
            .navigationTitle("提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { save(); dismiss() }
                }
            }
            .onAppear(perform: load)
            .onChange(of: enabled) { _, _ in save() }
            .onChange(of: hour) { _, _ in save() }
            .onChange(of: minute) { _, _ in save() }
        }
    }

    private var timeBinding: Binding<Date> {
        Binding {
            DayKey.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
        } set: { d in
            let c = DayKey.calendar.dateComponents([.hour, .minute], from: d)
            hour = c.hour ?? 21
            minute = c.minute ?? 0
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let s = repo.settings()
        hour = s.notifyHour
        minute = s.notifyMinute
        enabled = s.notifyEnabled
        Task {
            let status = await NotificationScheduler.authorizationStatus()
            denied = (status == .denied)
            if enabled && status == .notDetermined {
                _ = await NotificationScheduler.requestAuthorization()
            }
        }
    }

    private func save() {
        let s = repo.settings()
        s.notifyEnabled = enabled
        s.notifyHour = hour
        s.notifyMinute = minute
        repo.save()
        if enabled {
            Task {
                let ok = await NotificationScheduler.requestAuthorization()
                denied = !ok
                NotificationScheduler.reschedule(context: ctx)
            }
        } else {
            NotificationScheduler.reschedule(context: ctx)
        }
    }
}

// MARK: - 单位设置

struct UnitSettingsView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dismiss) private var dismiss2
    @State private var unit: WeightUnit = .jin
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("体重单位", selection: $unit) {
                        ForEach(WeightUnit.allCases, id: \.self) { u in
                            Text(u.rawValue).tag(u)
                        }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("1 公斤 = 2 斤。切换只影响显示，数据内部统一按公斤存储。")
                }
            }
            .navigationTitle("单位")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        let s = Repository(context: ctx).settings()
                        s.weightUnit = unit
                        Repository(context: ctx).save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                unit = Repository(context: ctx).settings().weightUnit
            }
        }
    }
}

// MARK: - 身体数据字段

struct BodyFieldsView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var fields: [String] = []
    @State private var newField = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(fields, id: \.self) { f in
                        Text(f)
                    }
                    .onDelete { idx in fields.remove(atOffsets: idx) }
                    .onMove { from, to in fields.move(fromOffsets: from, toOffset: to) }
                } header: {
                    Text("字段（可增删、可拖动排序）")
                }
                Section {
                    HStack {
                        TextField("新增字段，如 臀围", text: $newField)
                        Button("添加") {
                            let n = newField.trimmingCharacters(in: .whitespaces)
                            guard !n.isEmpty, !fields.contains(n) else { return }
                            fields.append(n)
                            newField = ""
                        }
                    }
                }
            }
            .navigationTitle("身体数据字段")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        let s = Repository(context: ctx).settings()
                        s.bodyFields = fields
                        Repository(context: ctx).save()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarLeading) { EditButton() }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                fields = Repository(context: ctx).settings().bodyFields
            }
        }
    }
}

// MARK: - 导出

struct ExportView: View {
    @Environment(\.modelContext) private var ctx
    @State private var csv = ""
    @State private var generated = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    Text("CSV 是汇总报表，用于查看/分析，不能用于恢复数据；换机或重装请使用“导出备份”（JSON 完整备份）。")
                        .font(Theme.Font.caption)
                        .foregroundStyle(.secondary)
                    PrimaryButton(title: "生成 CSV", color: Theme.Palette.water) { generate() }
                    if generated {
                        ShareLink(item: csv, preview: SharePreview("健身数据.csv")) {
                            Text("分享 / 存储 CSV")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(Theme.Palette.water.opacity(0.13), in: Capsule())
                                .foregroundStyle(Theme.Palette.water)
                        }
                        Text(csv.prefix(1200))
                            .font(.system(size: 11, design: .monospaced))
                            .padding(10)
                            .background(Theme.Palette.card, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding()
            }
            .background(Theme.Palette.background)
            .navigationTitle("导出数据")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func generate() {
        let repo = Repository(context: ctx)
        var lines = ["日期,类型,项目,数值,单位"]
        let cal = DayKey.calendar
        for offset in 0..<365 {
            guard let d = cal.date(byAdding: .day, value: -offset, to: DayKey.normalize(.now)) else { continue }
            let key = Fmt.fullDate(d)
            if let w = repo.weight(on: d) {
                lines.append("\(key),体重,,\(Fmt.g(w.weightKg)),kg")
            }
            let s = repo.daySummary(on: d)
            if s.hasFood {
                lines.append("\(key),碳水,,\(Fmt.g(s.carbs)),g")
                lines.append("\(key),蛋白质,,\(Fmt.g(s.protein)),g")
                lines.append("\(key),脂肪,,\(Fmt.g(s.fat)),g")
            }
            if s.waterML > 0 { lines.append("\(key),饮水,,\(s.waterML),ml") }
            for w in repo.workouts(on: d) {
                for e in w.sortedExercises {
                    let total = e.sortedSets.reduce(0) { $0 + $1.reps }
                    lines.append("\(key),训练,\"\(e.name)\",\(e.sets.count)组×\(total)次,")
                }
            }
        }
        csv = lines.joined(separator: "\n")
        generated = true
    }
}

// MARK: - 导出完整备份（JSON）

struct BackupExportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var backupURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    Text("完整备份包含全部训练、饮食、饮水、体重/围度记录、计划、目标与设置，可用于换机、重装或重新签名后恢复。")
                        .font(Theme.Font.body)
                    Text("备份文件包含个人健康数据，请妥善保管，不要分享给他人。")
                        .font(Theme.Font.caption)
                        .foregroundStyle(.secondary)
                    PrimaryButton(title: backupURL == nil ? "生成完整备份" : "重新生成完整备份", color: Theme.Palette.plan) {
                        generate()
                    }
                    if let backupURL {
                        ShareLink(item: backupURL, preview: SharePreview("FitBuddy_backup.json")) {
                            Text("分享 / 存储备份 JSON")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(Theme.Palette.plan.opacity(0.13), in: Capsule())
                                .foregroundStyle(Theme.Palette.plan)
                        }
                        Text("恢复方式：个人 → 导入备份 → 选择这个 JSON 文件。")
                            .font(Theme.Font.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let errorMessage {
                        Text("导出失败：\(errorMessage)")
                            .font(Theme.Font.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding()
            }
            .background(Theme.Palette.background)
            .navigationTitle("导出备份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }

    private func generate() {
        do {
            backupURL = try BackupImport.exportBackup()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
