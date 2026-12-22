import Foundation

/// 添加动作面板的大类。声明顺序就是列表顺序。
enum ExerciseMajor: String, CaseIterable, Identifiable {
    case legs = "臀腿"
    case chest = "胸"
    case back = "背"
    case shoulder = "肩"
    case arms = "手臂"
    case abs = "腹"
    case posture = "体态"
    case other = "其他动作"

    var id: String { rawValue }
}

/// 动作归类：小类就是动作本身，不再另起名字。
/// 内置归类写死在代码里（不碰已记录的 SwiftData 数据），自定义动作的归类存 UserDefaults。
enum ExerciseCatalog {
    /// 按现有计划/训练记录整理好的内置归类
    static let builtIn: [String: ExerciseMajor] = [
        // 臀腿
        "深蹲": .legs,
        "倒蹬机": .legs,
        "固定器械反蹲": .legs,
        "坐姿腿屈伸": .legs,
        "臀桥": .legs,

        // 胸
        "平板卧推": .chest,
        "上斜卧推": .chest,
        "悍马上斜卧推": .chest,
        "悍马推胸": .chest,
        "固定上推胸": .chest,
        "蝴蝶机夹胸": .chest,
        "站姿飞鸟机": .chest,

        // 背
        "引体向上": .back,
        "宽高位下拉": .back,
        "窄高位下拉": .back,
        "对握高位下拉": .back,
        "悍马高位下拉": .back,
        "悍马拉背": .back,
        "绳索划船": .back,
        "杠铃划船": .back,
        "单臂划船": .back,
        "悍马划船": .back,
        "大剪刀": .back,
        "山羊挺身": .back,

        // 肩
        "哑铃推肩": .shoulder,
        "固定器械推肩": .shoulder,
        "绳索侧平拉": .shoulder,
        "绳索侧拉": .shoulder,
        "蝴蝶机反向": .shoulder,
        "飞鸟递减组": .shoulder,
        "绳索面拉": .shoulder,

        // 手臂
        "二头弯举": .arms,
        "杠铃二头弯举": .arms,
        "直杆下压三头": .arms,
        "固定三头下压": .arms,

        // 腹
        "龙门架卷腹": .abs,
        "悬挂举腿": .abs,

        // 体态
        "平板支撑": .posture,
        "死虫式": .posture,
        "跪姿髋屈肌拉伸": .posture,

        // 其他
        "有氧": .other,
    ]

    private static let overrideKey = "exercise.major.v1"

    private static var overrides: [String: String] {
        UserDefaults.standard.dictionary(forKey: overrideKey) as? [String: String] ?? [:]
    }

    /// 优先取用户自定义的归类，其次内置表，都没有就落到「其他动作」
    static func major(for name: String) -> ExerciseMajor {
        if let raw = overrides[name], let m = ExerciseMajor(rawValue: raw) { return m }
        return builtIn[name] ?? .other
    }

    /// 记住自定义动作的归类
    static func assign(_ name: String, major: ExerciseMajor) {
        var map = overrides
        map[name] = major.rawValue
        UserDefaults.standard.set(map, forKey: overrideKey)
    }

    /// 大类 → 动作（大类固定顺序，动作按拼音 26 字母顺序）
    static func groups(for names: [String]) -> [(major: ExerciseMajor, names: [String])] {
        var bucket: [ExerciseMajor: [String]] = [:]
        for name in names {
            bucket[major(for: name), default: []].append(name)
        }
        return ExerciseMajor.allCases.compactMap { major in
            guard let list = bucket[major], !list.isEmpty else { return nil }
            return (major, list.sorted { sortKey($0) < sortKey($1) })
        }
    }

    /// 按拼音排序用的键（“26 字母顺序”）
    static func sortKey(_ text: String) -> String {
        let latin = NSMutableString(string: text) as CFMutableString
        CFStringTransform(latin, nil, kCFStringTransformToLatin, false)
        CFStringTransform(latin, nil, kCFStringTransformStripCombiningMarks, false)
        return (latin as String).lowercased()
    }
}
