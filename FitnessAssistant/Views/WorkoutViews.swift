import SwiftUI
import SwiftData

// ============================================================
//  训练录入
//  进入即预填当天分化块，直接可改
// ============================================================

struct WorkoutEntryView: View {
    let date: Date
    var onDone: () -> Void = {}

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var session: WorkoutSession?
    @State private var editingExercise: ExerciseEntry?
    @State private var showAddPicker = false
    @State private var loaded = false
    /// 当天计划的分化块名（只做标题，不预填动作）
    @State private var plannedBlockName = ""
    /// 当天已有记录时，设为休息日前弹确认
    @State private var confirmRestDay = false

    private var repo: Repository { Repository(context: ctx) }
    private var exercises: [ExerciseEntry] { session?.sortedExercises ?? [] }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    restToggle
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if exercises.isEmpty {
                    Section {
                        EmptyHint(title: "没有动作", action: "点下方添加")
                            .listRowBackground(Color.clear)
                    }
                }
                Section {
                    ForEach(exercises) { e in
                        exerciseRow(e)
                    }
                    .onDelete { idx in
                        let list = exercises
                        for i in idx { ctx.delete(list[i]) }
                        repo.save()
                    }
                    .onMove { from, to in
                        var list = exercises
                        list.move(fromOffsets: from, toOffset: to)
                        for (i, e) in list.enumerated() { e.order = i }
                        repo.save()
                    }
                }
                Section {
                    addRow.listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.Palette.background)
            .navigationTitle(titleName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { finish() }.fontWeight(.semibold)
                }
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
            }
            .sheet(item: $editingExercise) { ex in
                ExerciseEditor(exercise: ex)
            }
            .sheet(isPresented: $showAddPicker) {
                AddExerciseSheet(date: date,
                                 onPick: { handlePick($0) })
            }
        }
        .onAppear {
            load()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-addExercise") { showAddPicker = true }
            #endif
        }
    }

    private var titleName: String {
        if let s = session, !s.blockName.isEmpty { return s.blockName }
        return plannedBlockName.isEmpty ? "训练" : plannedBlockName
    }

    /// 进入时：已有训练就编辑；否则留空，等用户自己添加动作
    private func load() {
        guard !loaded else { return }
        loaded = true
        if let existing = repo.workouts(on: date).first {
            session = existing
            plannedBlockName = existing.blockName
            return
        }
        // 休息日没有分化块；平时只记块名，不建记录、不预填动作
        plannedBlockName = repo.isManualRestDay(date) ? "" : (repo.planDay(for: date)?.blockName ?? "")
        session = nil
    }

    private func finish() {
        if let s = session, s.exercises.isEmpty {
            repo.delete(s)
        }
        NotificationScheduler.reschedule(context: ctx)
        onDone()
        dismiss()
    }

    /// 设为休息日（保留已有训练记录，序列顺延）
    private var restToggle: some View {
        let isRest = repo.isManualRestDay(date)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if isRest {
                withAnimation(.snappy) {
                    repo.clearRestDay(date)
                    loaded = false
                    load()          // 取消休息后按计划补回当天分化块
                }
            } else if repo.recordedExerciseCount(on: date) > 0 {
                // 当天已有记录：先确认，避免误触直接删掉训练数据
                confirmRestDay = true
            } else {
                withAnimation(.snappy) {
                    repo.setRestDay(date)   // 那天的训练记录一并删掉
                    session = nil
                }
            }
        } label: {
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: isRest ? "arrow.uturn.backward" : "bed.double.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 20)
                Text(isRest ? "取消休息" : "设为休息日")
                    .font(Theme.Font.body)
                Spacer()
            }
            .foregroundStyle(isRest ? .secondary : Theme.Palette.workout)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill((isRest ? Color.secondary : Theme.Palette.workout).opacity(0.10))
            )
        }
        .buttonStyle(.plain)
        .alert("设为休息日？", isPresented: $confirmRestDay) {
            Button("取消", role: .cancel) {}
            Button("删除记录并设为休息日", role: .destructive) {
                withAnimation(.snappy) {
                    repo.setRestDay(date)   // 那天的训练记录一并删掉
                    session = nil
                }
            }
        } message: {
            Text("这一天已记录 \(repo.recordedExerciseCount(on: date)) 个动作，设为休息日后训练记录会被删除，且无法恢复。")
        }
    }

    // MARK: 动作卡

    private func exerciseRow(_ e: ExerciseEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if e.isCardio {
                        Image(systemName: "figure.run")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.Palette.workout)
                    }
                    Text(e.name).font(Theme.Font.cardTitle)
                }
                Text(e.summary).font(Theme.Font.tiny).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture { editingExercise = e }
    }

    private var addRow: some View {
        Button { showAddPicker = true } label: {
            Label("添加动作", systemImage: "plus.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.Palette.workout)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Theme.Palette.workout.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 添加

    private func newExercise(name: String) -> ExerciseEntry {
        let s = session ?? repo.newWorkout(on: date, blockName: plannedBlockName)
        session = s
        let e = ExerciseEntry(name: name, order: s.exercises.count)
        ctx.insert(e)
        e.session = s
        repo.save()
        return e
    }

    private func handlePick(_ choice: AddExerciseSheet.Choice) {
        switch choice {
        case .cardio:
            let e = newExercise(name: "有氧")
            e.isCardio = true
            e.minutes = 0
            repo.save()
        case .exercise(let name):
            let e = newExercise(name: name)
            let set = SetEntry(reps: 0, weightTiers: [], order: 0)
            ctx.insert(set)
            set.exercise = e
            repo.save()
        }
    }
}

// MARK: - 添加动作面板

struct AddExerciseSheet: View {
    enum Choice {
        case cardio
        /// 只带动作名，组数/次数/重量由用户手动填
        case exercise(name: String)
    }

    let date: Date
    var onPick: (Choice) -> Void

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var plans: [TrainingPlan]

    @State private var showCustom = false

    private var repo: Repository { Repository(context: ctx) }
    private var plan: TrainingPlan? { plans.first { $0.isActive } }

    /// 计划里的全部动作 + 有氧（按名字去重）
    private var exerciseNames: [String] {
        var names: [String] = []
        if let plan {
            names = plan.blocks
                .sorted { $0.order < $1.order }
                .flatMap(\.sortedExercises)
                .map(\.name)
        }
        names.append("有氧")
        var seen = Set<String>()
        return names.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private var grouped: [(major: ExerciseMajor, names: [String])] {
        ExerciseCatalog.groups(for: exerciseNames)
    }

    var body: some View {
        NavigationStack {
            List {
                // 自定义动作放最顶端
                Section {
                    Button {
                        showCustom = true
                    } label: {
                        Label("自定义动作", systemImage: "square.and.pencil")
                    }
                }

                // 大类按固定顺序，类内动作按拼音排
                ForEach(grouped, id: \.major) { g in
                    Section(g.major.rawValue) {
                        ForEach(g.names, id: \.self) { name in
                            row(name)
                        }
                    }
                }
            }
            .navigationTitle("添加动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
            .sheet(isPresented: $showCustom) {
                CustomExerciseSheet { name, major in
                    addCustom(name: name, major: major)
                }
            }
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-addCustom") {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    showCustom = true
                }
                #endif
            }
        }
    }

    private func row(_ name: String) -> some View {
        Button {
            // 有氧走另一套记录（分钟），其余动作建普通动作
            if name == "有氧" { onPick(.cardio) } else { onPick(.exercise(name: name)) }
            dismiss()
        } label: {
            HStack {
                if name == "有氧" {
                    Label(name, systemImage: "figure.run").foregroundStyle(.primary)
                } else {
                    Text(name).foregroundStyle(.primary)
                }
                Spacer()
            }
        }
    }

    /// 自定义动作：记住类别；计划里没有同名动作时加进「自定义」块，下次列表里就有
    private func addCustom(name: String, major: ExerciseMajor) {
        ExerciseCatalog.assign(name, major: major)
        let exists = plan?.blocks.contains { $0.exercises.contains { $0.name == name } } ?? false
        if !exists { storeInPlan(name) }
        onPick(.exercise(name: name))
        dismiss()
    }

    private func storeInPlan(_ name: String) {
        var p = plan
        if p == nil {
            let np = TrainingPlan(anchorDate: .now)
            ctx.insert(np)
            repo.save()
            p = np
        }
        guard let p else { return }
        let block: PlanBlock
        if let existing = p.blocks.first(where: { $0.name == "自定义" }) {
            block = existing
        } else {
            let b = PlanBlock(name: "自定义", order: p.blocks.count)
            ctx.insert(b)
            b.plan = p
            block = b
        }
        let e = PlanExercise(name: name, targetSets: 4, targetReps: 10, order: block.exercises.count)
        ctx.insert(e)
        e.block = block
        repo.save()
    }
}

// MARK: - 自定义动作

/// 必须先选大类，添加后动作就落在对应大类下
private struct CustomExerciseSheet: View {
    let onAdd: (String, ExerciseMajor) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var major: ExerciseMajor?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var valid: Bool { !trimmedName.isEmpty && major != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section("动作名") {
                    TextField("如：悍马推胸", text: $name)
                }
                Section("大类") {
                    Picker("大类", selection: $major) {
                        ForEach(ExerciseMajor.allCases) { m in
                            Text(m.rawValue).tag(Optional(m))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("自定义动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        guard let major else { return }
                        onAdd(trimmedName, major)
                        dismiss()
                    }
                    .disabled(!valid)
                }
            }
        }
    }
}

// MARK: - 动作编辑器

struct ExerciseEditor: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Bindable var exercise: ExerciseEntry

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("名称").foregroundStyle(.secondary)
                        Spacer()
                        TextField("动作名", text: $exercise.name)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("器械").foregroundStyle(.secondary)
                        Spacer()
                        TextField("可选", text: $exercise.equipment)
                            .multilineTextAlignment(.trailing)
                    }
                }

                if exercise.isCardio {
                    Section {
                        HStack {
                            Text("时长").foregroundStyle(.secondary)
                            Spacer()
                            TextField("30", value: Binding(
                                get: { exercise.minutes },
                                set: { exercise.minutes = max(0, $0); repo.save() }
                            ), format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                            Text("分钟").foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Section {
                        ForEach(Array(exercise.sortedSets.enumerated()),
                                id: \.element.persistentModelID) { i, set in
                            SetRowView(index: i, set: set)
                        }
                        .onDelete { idx in
                            let list = exercise.sortedSets
                            for i in idx { ctx.delete(list[i]) }
                            renumber()
                        }
                        .onMove { from, to in
                            var list = exercise.sortedSets
                            list.move(fromOffsets: from, toOffset: to)
                            for (i, s) in list.enumerated() { s.order = i }
                            repo.save()
                        }
                    } header: {
                        HStack {
                            Text("组")
                            Spacer()
                            EditButton()
                        }
                    }
                }
            }
            .navigationTitle("编辑动作")
            .navigationBarTitleDisplayMode(.inline)
            .onDisappear { repo.save() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { repo.save(); dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    if !exercise.isCardio {
                        Button(action: addSet) { Image(systemName: "plus") }
                    }
                }
            }
        }
    }

    /// 新增一组，沿用上一组的次数与重量
    private func addSet() {
        let last = exercise.sortedSets.last
        let s = SetEntry(reps: last?.reps ?? 10,
                         seconds: last?.seconds ?? 0,
                         weightTiers: (last?.weightTiers.first ?? 0) > 0 ? [last!.weightTiers[0]] : [],
                         eachSide: last?.eachSide ?? false,
                         order: exercise.sets.count)
        ctx.insert(s)
        s.exercise = exercise
        repo.save()
    }

    private func renumber() {
        for (i, s) in exercise.sortedSets.enumerated() { s.order = i }
        repo.save()
    }
}

// MARK: - 单组（次数/重量，只有一层，不再展开）

struct SetRowView: View {
    let index: Int
    @Bindable var set: SetEntry

    @Environment(\.modelContext) private var ctx

    private var repo: Repository { Repository(context: ctx) }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 18)

            if set.seconds > 0 {
                numCell(value: Binding(get: { Double(set.seconds) },
                                       set: { set.seconds = Int($0); repo.save() }),
                        suffix: "秒")
            } else {
                numCell(value: Binding(get: { Double(set.reps) },
                                       set: { set.reps = Int($0); repo.save() }),
                        suffix: "次")
            }

            weightCell
        }
        .padding(.vertical, 2)
        .onAppear {
            // 历史数据里的递减组折叠成单个重量
            if set.weightTiers.count > 1 {
                set.weightTiers = [set.weightTiers[0]]
                repo.save()
            }
        }
    }

    private func numCell(value: Binding<Double>, suffix: String) -> some View {
        HStack(spacing: 3) {
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 17, weight: .semibold))
            Text(suffix).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(Theme.Palette.controlFill, in: RoundedRectangle(cornerRadius: 8))
    }

    /// 重量：一组就是一个重量，留空即自重
    private var weightCell: some View {
        HStack(spacing: 3) {
            TextField("自重", text: weightText)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 17, weight: .semibold))
            Text("kg").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(Theme.Palette.workout.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var weightText: Binding<String> {
        Binding(
            get: {
                let w = set.weightTiers.first ?? 0
                if w <= 0 { return "" }
                return w == w.rounded() ? String(Int(w)) : String(w)
            },
            set: { text in
                let v = Fmt.parse(text) ?? 0
                set.weightTiers = v > 0 ? [v] : []
                repo.save()
            }
        )
    }

}

// MARK: - 训练详情（只读）

struct WorkoutDetailView: View {
    let session: WorkoutSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Space.sm) {
                    ForEach(session.sortedExercises) { e in
                        HealthCard {
                            HStack {
                                Text(e.name).font(Theme.Font.cardTitle)
                                Spacer()
                                Text("\(e.sets.count) 组").font(Theme.Font.tiny).foregroundStyle(.secondary)
                            }
                            ForEach(Array(e.sortedSets.enumerated()), id: \.offset) { i, s in
                                HStack {
                                    Text("\(i + 1)").font(Theme.Font.tiny)
                                        .foregroundStyle(.secondary).frame(width: 18, alignment: .leading)
                                    Text(s.summarySignature).font(Theme.Font.caption)
                                    Spacer()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, Theme.Space.xs)
            }
            .background(Theme.Palette.background)
            .navigationTitle(session.blockName.isEmpty ? "训练" : session.blockName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
