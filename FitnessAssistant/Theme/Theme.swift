import SwiftUI

// ============================================================
//  Theme — 全 App 唯一设计令牌
//  参考 Apple 健康 App 的视觉风格
// ============================================================

enum Theme {

    // MARK: - 间距（4pt 网格）
    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 22
        static let xl: CGFloat = 32
    }

    // MARK: - 圆角
    enum Radius {
        static let card: CGFloat = 22
        static let control: CGFloat = 11
    }

    // MARK: - 颜色
    enum Palette {
        static let background = Color(.systemGroupedBackground)
        static let card = Color(.secondarySystemGroupedBackground)
        static let controlFill = Color(.tertiarySystemFill)

        // 类别色（与健康 App 对齐）
        static let workout = Color(red: 0.04, green: 0.52, blue: 1.00)   // 系统蓝 #0A84FF
        static let diet    = Color(red: 0.20, green: 0.78, blue: 0.35)   // 绿
        static let weight  = Color(red: 0.69, green: 0.32, blue: 0.87)   // 紫
        static let body    = Color(red: 0.69, green: 0.32, blue: 0.87)   // 紫
        static let water   = Color(red: 0.35, green: 0.78, blue: 0.98)   // 青蓝
        static let plan    = Color(red: 0.35, green: 0.34, blue: 1.00)   // 靛蓝

        // 状态
        static let warning = Color(red: 1.00, green: 0.58, blue: 0.00)   // 超标橙
        static let over    = Color(red: 1.00, green: 0.27, blue: 0.23)
        static let ok      = Color(red: 0.20, green: 0.78, blue: 0.35)

        static let chartBar = Color(.quaternaryLabel)
    }

    // MARK: - 字体
    enum Font {
        static let hero        = SwiftUI.Font.system(size: 44, weight: .bold)
        static let metric      = SwiftUI.Font.system(size: 28, weight: .bold)
        static let unit        = SwiftUI.Font.system(size: 15, weight: .semibold)
        static let pageTitle   = SwiftUI.Font.system(size: 34, weight: .bold)
        static let sectionTitle = SwiftUI.Font.system(size: 20, weight: .bold)
        static let cardTitle   = SwiftUI.Font.system(size: 16, weight: .semibold)
        static let label       = SwiftUI.Font.system(size: 14)
        static let body        = SwiftUI.Font.system(size: 16)
        static let caption     = SwiftUI.Font.system(size: 14)
        static let tiny        = SwiftUI.Font.system(size: 11, weight: .medium)
    }
}

// MARK: - 数字格式

enum Fmt {
    static func g(_ v: Double) -> String {
        v == v.rounded() ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
    static func int(_ v: Double) -> String { String(format: "%.0f", v) }

    /// 解析用户输入的数字：兼容小数点、全角句号「。」、全角数字与逗号
    static func parse(_ text: String) -> Double? {
        var s = ""
        for ch in text {
            switch ch {
            case "0"..."9":
                s.append(ch)
            case "０"..."９":
                if let v = ch.unicodeScalars.first?.value, let scalar = UnicodeScalar(v - 0xFEE0) {
                    s.append(Character(scalar))
                }
            case ".", "。", "．", ",", "，":
                if !s.contains(".") { s.append(".") }
            case "-":
                s.append("-")
            default:
                break
            }
        }
        guard !s.isEmpty, s != "-", s != "." else { return nil }
        return Double(s)
    }

    /// 输入框里显示的数字：0 显示为空、整数不带小数
    static func plain(_ v: Double) -> String {
        if v == 0 { return "" }
        if v == v.rounded() { return String(format: "%.0f", v) }
        if (v * 10).rounded() == v * 10 { return String(format: "%.1f", v) }
        return String(format: "%.2f", v)
    }

    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f.string(from: d)
    }

    static func fullDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: d)
    }

    static func weekday(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEEE"
        return f.string(from: d)
    }

    static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }


    /// 毫升 → 升：250 → 0.25，1250 → 1.25，2500 → 2.5，2000 → 2
    static func water(_ ml: Int) -> String {
        let v = Double(ml) / 1000.0
        if v == v.rounded() { return String(format: "%.0f", v) }
        if (v * 10).rounded() == v * 10 { return String(format: "%.1f", v) }
        return String(format: "%.2f", v)
    }
}