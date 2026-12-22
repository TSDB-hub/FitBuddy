import SwiftUI
import SwiftData

// MARK: - 训练计划管理

struct TrainingPlanView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var plans: [TrainingPlan]

    @State private var newBlockName = ""
    @State private var showAdd = false

    private var repo: Repository { Repository(context: ctx) }
    private var plan: TrainingPlan? { plans.first { $0.isActive } }

    var body: some View {
        NavigationStack {
            List {
                if let plan {
                    Section {
                        HStack {
                            Text("练\(plan.trainDays)休1")
                            Spacer()
                            Text(chineseNum(plan.trainDays) + "分化")
                                .foregroundStyle(.secondary)
                        }
                        DatePicker("起点", selection: Binding(
                            get: { plan.anchorDate },
                            set: { plan.anchorDate = DayKey.normalize($0); repo.save() }
                        ), displayedComponents: .date)
                    } header: {
                        Text("循环")
                    }

                    Section {
                        ForEach(Array(plan.order.enumerated()), id: \.offset) { i, name in
                            HStack {
                                Text("\(i + 1)").foregroundStyle(.tertiary).frame(width: 20)
                                Text(name)
                                Spacer()
                            }
                        }
                        .onMove { from, to in
                            var o = plan.order
                            o.move(fromOffsets: from, toOffset: to)
                            plan.order = o
                            repo.save()
                        }
                        .onDelete { idx in
                            var o = plan.order
                            o.remove(atOffsets: idx)
                            plan.order = o
                            repo.save()
                        }
                        Menu {
                            ForEach(plan.blocks.filter { !plan.order.contains($0.name) }
                                .sorted(by: { $0.order < $1.order })) { b in
                                Button(b.name) {
                                    var o = plan.order
                                    o.append(b.name)
                                    plan.order = o
                                    repo.save()
                                }
                            }
                        } label: {
                            Label("加入训练顺序", systemImage: "plus.circle.fill")
                        }
                    } header: {
                        HStack {
                            Text("训练顺序")
                            Spacer()
                            EditButton()
                        }
                    }

                    Section("不占训练日") {
                        ForEach(repo.accessoryBlocks()) { b in
                            Text(b.name)
                        }
                    }
                }
            }
            .navigationTitle("训练计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .alert("新建动作块", isPresented: $showAdd) {
                TextField("名称", text: $newBlockName)
                Button("创建") { createBlock() }
                Button("取消", role: .cancel) { newBlockName = "" }
            }
        }
    }

    private func chineseNum(_ n: Int) -> String {
        let d = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        return n >= 0 && n <= 10 ? d[n] : "\(n)"
    }

    private func createBlock() {
        let n = newBlockName.trimmingCharacters(in: .whitespaces)
        newBlockName = ""
        guard !n.isEmpty else { return }
        var p = plan
        if p == nil {
            let np = TrainingPlan(anchorDate: .now)
            ctx.insert(np)
            repo.save()
            p = np
        }
        guard let p, !p.blocks.contains(where: { $0.name == n }) else { return }
        let b = PlanBlock(name: n, order: p.blocks.count)
        ctx.insert(b)
        b.plan = p
        repo.save()
    }
}
