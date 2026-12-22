import SwiftUI
import SwiftData

@main
struct FitnessAssistantApp: App {
    let container: ModelContainer

    init() {
        BackupImport.importIfNeeded()
        let config = ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: false)
        do {
            container = try ModelContainer(for: AppSchema.schema, configurations: config)
        } catch {
            // 迁移失败：先把旧库整体备份，再建新库。绝不静默丢数据。
            print("[App] 存储打开失败：\(error)")
            let backup = FitnessAssistantApp.backupStore()
            print("[App] 旧库已备份到：\(backup ?? "（无旧库）")")
            container = (try? ModelContainer(for: AppSchema.schema, configurations: config))
                ?? (try! ModelContainer(for: AppSchema.schema,
                                        configurations: ModelConfiguration(schema: AppSchema.schema,
                                                                           isStoredInMemoryOnly: true)))
        }
        SeedData.seedIfNeeded(context: container.mainContext)
    }

    /// 把默认存储文件（含 -wal/-shm）改名备份，返回备份目录
    private static func backupStore() -> String? {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let stamp = Int(Date().timeIntervalSince1970)
        let backupDir = support.appendingPathComponent("Backup-\(stamp)", isDirectory: true)
        let names = ["default.store", "default.store-wal", "default.store-shm"]
        let existing = names.filter { fm.fileExists(atPath: support.appendingPathComponent($0).path) }
        guard !existing.isEmpty else { return nil }
        do {
            try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
            for n in existing {
                try fm.moveItem(at: support.appendingPathComponent(n),
                                to: backupDir.appendingPathComponent(n))
            }
            return backupDir.path
        } catch {
            print("[App] 备份失败：\(error)")
            return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .onAppear {
                    // 启动顺手清掉历史遗留的 0 ml 空壳饮水记录
                    Repository(context: container.mainContext).pruneEmptyWater()
                    // 每次启动重排未来 7 天的提醒
                    NotificationScheduler.reschedule(context: container.mainContext)
                }
        }
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var ctx
    @State private var tab: MainTab = RootView.initialTab

    /// DEBUG 下的调试辅助：通过启动参数指定初始 Tab
    static var initialTab: MainTab {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count {
            switch args[i + 1] {
            case "history": return .history
            case "profile": return .profile
            default: return .today
            }
        }
        #endif
        return .today
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .today:   TodayView()
                case .history: HistoryView()
                case .profile: ProfileView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingTabBar(selection: $tab)
                .padding(.bottom, 2)
        }
        .background(Theme.Palette.background)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                NotificationScheduler.reschedule(context: ctx)
            }
        }
    }
}

/// 冷启动时把旧 App 导出的备份（Documents/FitBuddy_backup.json）导入当前存储。
/// 必须在创建 ModelContainer 之前调用。
enum BackupImport {
    private struct Payload: Codable {
        var version: Int
        var store: String
        var majorOverrides: [String: String]?
    }

    static let fileName = "FitBuddy_backup.json"

    enum ImportError: LocalizedError {
        case invalidFormat
        var errorDescription: String? { "备份文件内容不正确" }
    }

    private struct Decoded {
        let store: Data
        let majorOverrides: [String: String]?
    }

    private static func decode(_ data: Data) throws -> Decoded {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.version == 1,
              let storeData = Data(base64Encoded: payload.store),
              storeData.starts(with: Array("SQLite format 3\0".utf8)) else {
            throw ImportError.invalidFormat
        }
        return Decoded(store: storeData, majorOverrides: payload.majorOverrides)
    }

    /// 校验用户选中的备份文件并暂存到 Documents，等下次启动时导入。
    static func stage(from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        _ = try decode(data)
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw ImportError.invalidFormat
        }
        try data.write(to: docs.appendingPathComponent(fileName), options: .atomic)
    }

    static func importIfNeeded() {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first,
              let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let file = docs.appendingPathComponent(fileName)
        guard fm.fileExists(atPath: file.path) else { return }
        do {
            let decoded = try decode(try Data(contentsOf: file))
            let storeData = decoded.store
            try fm.createDirectory(at: support, withIntermediateDirectories: true)
            for n in ["default.store", "default.store-wal", "default.store-shm"] {
                let u = support.appendingPathComponent(n)
                if fm.fileExists(atPath: u.path) { try fm.removeItem(at: u) }
            }
            try storeData.write(to: support.appendingPathComponent("default.store"), options: .atomic)
            if let majorOverrides = decoded.majorOverrides, !majorOverrides.isEmpty {
                let key = "exercise.major.v1"
                var merged = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
                merged.merge(majorOverrides, uniquingKeysWith: { _, new in new })
                UserDefaults.standard.set(merged, forKey: key)
            }
            try? fm.removeItem(at: file)
            print("[BackupImport] 导入完成")
        } catch {
            print("[BackupImport] 导入失败：\(error)")
        }
    }
}
