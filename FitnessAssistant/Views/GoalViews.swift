import SwiftUI
import SwiftData

// ============================================================
//  TrainingGoalView — 训练目标（按板块分组，板块可增删）
// ============================================================

struct TrainingGoalView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \GoalGroup.order) private var groups: [GoalGroup]

    @State private var showNewGroup = false
    @State private var newGroupName = ""
    @State private var renaming: GoalGroup?
    @State private var renameText = ""
    @State private var addingTo: GoalGroup?
    @State private var editingGoal: GoalItem?

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups) { g in
                    Section {
                        ForEach(g.sortedGoals) { item in
                            Button { editingGoal = item } label: { goalRow(item) }
                                .buttonStyle(.plain)
                        }
                        .onDelete { idx in
                            let sorted = g.sortedGoals
                            for i in idx { ctx.delete(sorted[i]) }
                            repo.save()
                        }

                        Button { addingTo = g } label: {
                            Label("添加目标", systemImage: "plus.circle.fill")
                                .font(Theme.Font.body)
                        }
                    } header: {
                        HStack {
                            Text(g.name)
                            Spacer()
                            Menu {
                                Button {
                                    renameText = g.name
                                    renaming = g
                                } label: {
                                    Label("重命名板块", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    deleteGroup(g)
                                } label: {
                                    Label("删除板块", systemImage: "trash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28, height: 22)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                }
            }
            .overlay {
                if groups.isEmpty {
                    ContentUnavailableView("还没有板块", systemImage: "target",
                                           description: Text("右上角 ＋ 新建一个板块"))
                }
            }
            .navigationTitle("训练目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Button { newGroupName = ""; showNewGroup = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .alert("新建板块", isPresented: $showNewGroup) {
                TextField("名称（如 胸）", text: $newGroupName)
                Button("创建") { createGroup() }
                Button("取消", role: .cancel) { newGroupName = "" }
            }
            .alert("重命名板块", isPresented: Binding(
                get: { renaming != nil },
                set: { if !$0 { renaming = nil } }
            )) {
                TextField("名称", text: $renameText)
                Button("保存") { applyRename() }
                Button("取消", role: .cancel) { renaming = nil }
            }
            .sheet(item: $addingTo) { g in
                GoalEditor(group: g, existing: nil)
            }
            .sheet(item: $editingGoal) { item in
                GoalEditor(group: item.group, existing: item)
            }
        }
    }

    private func goalRow(_ item: GoalItem) -> some View {
        HStack {
            Text(item.name)
                .font(Theme.Font.body)
                .foregroundStyle(.primary)
            Spacer()
            if item.targetWeightKg > 0 {
                Text("\(Fmt.g(item.targetWeightKg)) kg")
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private func createGroup() {
        let n = newGroupName.trimmingCharacters(in: .whitespaces)
        newGroupName = ""
        guard !n.isEmpty else { return }
        let g = GoalGroup(name: n, order: (groups.map(\.order).max() ?? -1) + 1)
        ctx.insert(g)
        repo.save()
    }

    private func applyRename() {
        let n = renameText.trimmingCharacters(in: .whitespaces)
        defer { renaming = nil }
        guard let g = renaming, !n.isEmpty else { return }
        g.name = n
        repo.save()
    }

    private func deleteGroup(_ g: GoalGroup) {
        ctx.delete(g)
        repo.save()
    }
}

// ============================================================
//  GoalEditor — 单条目标（动作 + 目标重量）
// ============================================================

struct GoalEditor: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    let group: GoalGroup?
    var existing: GoalItem?

    @State private var name = ""
    @State private var weightText = ""

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("动作名称", text: $name)
                    HStack {
                        Text("目标重量")
                        Spacer()
                        TextField("0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text("kg").foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("重量留空表示只记动作、不限重量。")
                }

                if existing != nil {
                    Section {
                        Button("删除目标", role: .destructive) { deleteGoal() }
                    }
                }
            }
            .navigationTitle(existing == nil ? "添加目标" : "编辑目标")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: load)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { commit() }
                }
            }
        }
    }

    private func load() {
        guard let e = existing else { return }
        name = e.name
        weightText = e.targetWeightKg > 0 ? Fmt.g(e.targetWeightKg) : ""
    }

    private func commit() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { dismiss(); return }
        let w = Fmt.parse(weightText) ?? 0
        if let e = existing {
            e.name = n
            e.targetWeightKg = w
        } else if let g = group {
            let item = GoalItem(name: n, targetWeightKg: w, order: g.goals.count)
            ctx.insert(item)
            item.group = g
        }
        repo.save()
        dismiss()
    }

    private func deleteGoal() {
        if let e = existing { ctx.delete(e) }
        repo.save()
        dismiss()
    }
}
