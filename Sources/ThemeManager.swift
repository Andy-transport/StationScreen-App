import SwiftUI
import UIKit

// MARK: - 11 套主题配色（对齐网页端「设置 → 主题配色」）
// 跟随系统 / 彩色 / 新年红金 / 浅色 / 深色 / 随站（旧）/ 丰台金黄 / 冰城青蓝 / 铁路蓝 / 夜间暗红 / 京张绿
// 选择持久化到 UserDefaults（stationscreen.theme），全 App 实时生效。

/// 主题预览色块（网页端 THEME_OPTIONS 的 swatch 颜色）。
struct ThemeSwatch {
    let colors: [UInt32]
}

enum ThemeChoice: String, CaseIterable, Identifiable {
    case system
    case color
    case newyear
    case light
    case dark
    case auto
    case fengtai
    case harbin
    case railblue
    case darkred
    case green

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .color: return "彩色"
        case .newyear: return "新年红金"
        case .light: return "浅色"
        case .dark: return "深色"
        case .auto: return "随站（旧）"
        case .fengtai: return "丰台金黄"
        case .harbin: return "冰城青蓝"
        case .railblue: return "铁路蓝"
        case .darkred: return "夜间暗红"
        case .green: return "京张绿"
        }
    }

    var swatch: ThemeSwatch {
        switch self {
        case .system: return ThemeSwatch(colors: [0xF4F0E6, 0x0B1118])
        case .color: return ThemeSwatch(colors: [0xF3D38E, 0xAEE0F2, 0xAADFB7])
        case .newyear: return ThemeSwatch(colors: [0x8F1625, 0xFFD36A, 0xB5222E])
        case .light: return ThemeSwatch(colors: [0xF4F0E6])
        case .dark: return ThemeSwatch(colors: [0x0B1118])
        case .auto: return ThemeSwatch(colors: [0xEDC16F, 0x86D9F1])
        case .fengtai: return ThemeSwatch(colors: [0xEDC16F])
        case .harbin: return ThemeSwatch(colors: [0x86D9F1])
        case .railblue: return ThemeSwatch(colors: [0x75B9FF])
        case .darkred: return ThemeSwatch(colors: [0xEE927D])
        case .green: return ThemeSwatch(colors: [0x8FD5A8])
        }
    }

    /// 「随站（旧）」与旧五套固定站色预设：保留原深色站色底。
    var isLegacyDarkPreset: Bool {
        switch self {
        case .auto, .fengtai, .harbin, .railblue, .darkred, .green: return true
        default: return false
        }
    }

    /// 固定强调色（不随当前车站变化）；system / color / light / dark / auto 返回 nil 表示随站取色。
    var fixedAccentHex: UInt32? {
        switch self {
        case .fengtai: return 0xD4A017
        case .harbin: return 0x38BDF8
        case .railblue: return 0x2563EB
        case .darkred: return 0xB91C1C
        case .green: return 0x22C55E
        default: return nil
        }
    }

    /// 固定明暗：nil 表示跟随系统（仅 system）。
    var fixedScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light, .color: return .light
        default: return .dark
        }
    }

    var summary: String {
        switch self {
        case .system: return "按操作系统的浅色 / 深色偏好切换；强调色随当前车站取站色。"
        case .color: return "随站色相的高饱和柔和浅色底。"
        case .newyear: return "独立节庆主题：喜庆红金，顶部可显示细窄新年祝福条，不随站色变化。"
        case .light: return "固定浅色底；强调色随当前车站取站色。"
        case .dark: return "固定深色底；强调色随当前车站取站色。"
        case .auto: return "保留原深色站色：强调色随当前车站。"
        case .fengtai: return "固定丰台金黄 #D4A017（原深色底）。"
        case .harbin: return "固定冰城青蓝 #38BDF8（原深色底）。"
        case .railblue: return "固定铁路蓝 #2563EB（原深色底）。"
        case .darkred: return "固定夜间暗红 #B91C1C（原深色底）。"
        case .green: return "固定京张绿 #22C55E（原深色底）。"
        }
    }
}

/// 车站站色（北京丰台 = 金黄；哈尔滨 = 冰城青蓝；其余车站按名称固定取 铁路蓝 / 夜间暗红 / 京张绿 之一）。
enum StationTone: String {
    case fengtai, harbin, railblue, darkred, green

    var accentHex: UInt32 {
        switch self {
        case .fengtai: return 0xD4A017
        case .harbin: return 0x38BDF8
        case .railblue: return 0x2563EB
        case .darkred: return 0xB91C1C
        case .green: return 0x22C55E
        }
    }

    /// 浅色主题底的柔和站色（网页端 THEME_META_COLORS.light）。
    var lightBackgroundHex: UInt32 {
        switch self {
        case .fengtai: return 0xF4F0E6
        case .harbin: return 0xEEF4F7
        case .railblue: return 0xEEF2F8
        case .darkred: return 0xF8EFEC
        case .green: return 0xEEF5EE
        }
    }

    /// 彩色主题的高饱和柔和浅色底（网页端 THEME_META_COLORS.color）。
    var colorfulBackgroundHex: UInt32 {
        switch self {
        case .fengtai: return 0xF3D38E
        case .harbin: return 0xAEE0F2
        case .railblue: return 0xA9C9F2
        case .darkred: return 0xF0B7A8
        case .green: return 0xAADFB7
        }
    }

    static func resolve(stationID: String, stationName: String) -> StationTone {
        if stationID == "fengtai" || stationName.contains("丰台") { return .fengtai }
        if stationID == "harbin" || stationName.contains("哈尔滨") { return .harbin }
        let key = stationName.isEmpty ? stationID : stationName
        var hash: UInt32 = 2166136261
        for scalar in key.unicodeScalars {
            hash ^= UInt32(scalar.value)
            hash = hash &* 16777619
        }
        switch hash % 3 {
        case 0: return .railblue
        case 1: return .darkred
        default: return .green
        }
    }
}

/// 解析后的完整配色表：Theme 的每个颜色都从这里读取。
struct ThemePalette {
    let choice: ThemeChoice
    let isDark: Bool
    let isFestive: Bool
    let background: Color
    let panel: Color
    let panelRaised: Color
    let border: Color
    let borderStrong: Color
    let gold: Color
    let goldSoft: Color
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let green: Color
    let blue: Color
    let cyan: Color
    let gray: Color
    let red: Color
    let toneGold: Color
    let toneBlue: Color
    let toneIce: Color
    let orange: Color
    let shadow: Color
    /// 新年红金主题顶部的细窄祝福条文案（其它主题为 nil）。
    let bannerText: String?
}

/// 全局主题 / 字号 / 减少动效状态。选择实时生效并持久化到 UserDefaults。
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    static let storageKey = "stationscreen.theme"
    static let fontScaleKey = "stationscreen.fontScale"
    static let reduceMotionKey = "stationscreen.reduceMotion"
    static let bannerKey = "stationscreen.newyearBanner"
    static let legacyAppearanceKey = "stationscreen.appearance"
    /// 1.0.7 (11)：升级后一次性强制切到新年红金（满屏深红对齐网页版），之后用户仍可在设置里切换。
    static let forcedNewyearKey = "stationscreen.theme.forcedNewyear.v11"

    @Published private(set) var choice: ThemeChoice
    @Published private(set) var palette: ThemePalette
    @Published private(set) var revision: Int = 0
    @Published var fontScale: CGFloat
    @Published var reduceMotion: Bool {
        didSet { UserDefaults.standard.set(reduceMotion, forKey: ThemeManager.reduceMotionKey) }
    }
    @Published var bannerEnabled: Bool {
        didSet { UserDefaults.standard.set(bannerEnabled, forKey: ThemeManager.bannerKey) }
    }

    private var systemDark: Bool
    private var stationTone: StationTone = .fengtai

    private init() {
        let defaults = UserDefaults.standard
        var initialChoice: ThemeChoice = .newyear
        let forceNewyear = !defaults.bool(forKey: ThemeManager.forcedNewyearKey)
        if forceNewyear {
            // 存量用户此前保存的主题（跟随系统/浅色/深色等）会盖掉红金默认，导致打开不是满屏深红；
            // 本次升级一次性强制红金并写回，标记后不再覆盖用户后续选择。
            initialChoice = .newyear
            defaults.set(ThemeChoice.newyear.rawValue, forKey: ThemeManager.storageKey)
            defaults.set(true, forKey: ThemeManager.forcedNewyearKey)
            defaults.set(true, forKey: ThemeManager.bannerKey)
        } else if let raw = defaults.string(forKey: ThemeManager.storageKey), let parsed = ThemeChoice(rawValue: raw) {
            initialChoice = parsed
        } else if let legacy = defaults.string(forKey: ThemeManager.legacyAppearanceKey) {
            // 旧版本只有 跟随系统 / 深色 / 浅色 三档，迁移到新主题。
            switch legacy {
            case "dark": initialChoice = .dark
            case "light": initialChoice = .light
            default: initialChoice = .system
            }
        }
        let storedScale = defaults.object(forKey: ThemeManager.fontScaleKey) as? Double ?? 1.0
        let scale = ThemeManager.clampFontScale(CGFloat(storedScale))
        let storedReduce = defaults.object(forKey: ThemeManager.reduceMotionKey) as? Bool ?? false
        let storedBanner = defaults.object(forKey: ThemeManager.bannerKey) as? Bool ?? true
        let systemDark: Bool
        if let style = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow })?.traitCollection.userInterfaceStyle {
            systemDark = style == .dark
        } else {
            systemDark = ThemeManager.screenIsDark()
        }
        self.choice = initialChoice
        self.fontScale = scale
        self.reduceMotion = storedReduce
        self.bannerEnabled = storedBanner
        self.systemDark = systemDark
        self.palette = ThemeManager.makePalette(choice: initialChoice, systemDark: systemDark, tone: .fengtai)
    }

    static func clampFontScale(_ value: CGFloat) -> CGFloat {
        let v = value.isFinite ? value : 1.0
        return min(1.3, max(0.9, (v * 100).rounded() / 100))
    }

    /// 根视图使用的 preferredColorScheme（nil = 跟随系统）。
    var preferredScheme: ColorScheme? {
        switch choice {
        case .system: return nil
        case .light, .color: return .light
        default: return .dark
        }
    }

    var fontScaleLabel: String {
        "\(Int((fontScale * 100).rounded()))%"
    }

    static func screenIsDark() -> Bool {
        UIScreen.main.traitCollection.userInterfaceStyle == .dark
    }

    func setChoice(_ next: ThemeChoice) {
        guard next != choice else { return }
        choice = next
        UserDefaults.standard.set(next.rawValue, forKey: ThemeManager.storageKey)
        if next == .system {
            // 切回「跟随系统」时，直接从屏幕 trait 读取真实的系统明暗（不受此前强制主题影响）。
            systemDark = ThemeManager.screenIsDark()
        }
        rebuild()
    }

    func setSystemDark(_ dark: Bool) {
        guard dark != systemDark else { return }
        systemDark = dark
        if choice == .system { rebuild() }
    }

    func setStation(id: String, name: String) {
        let tone = StationTone.resolve(stationID: id, stationName: name)
        guard tone != stationTone else { return }
        stationTone = tone
        rebuild()
    }

    func setFontScale(_ value: CGFloat) {
        let next = ThemeManager.clampFontScale(value)
        fontScale = next
        UserDefaults.standard.set(Double(next), forKey: ThemeManager.fontScaleKey)
    }

    private func rebuild() {
        palette = ThemeManager.makePalette(choice: choice, systemDark: systemDark, tone: stationTone)
        revision &+= 1
        objectWillChange.send()
    }

    // MARK: - 调色板生成

    private static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        let tt = min(1, max(0, t))
        let ar = Double((a >> 16) & 0xFF), ag = Double((a >> 8) & 0xFF), ab = Double(a & 0xFF)
        let br = Double((b >> 16) & 0xFF), bg = Double((b >> 8) & 0xFF), bb = Double(b & 0xFF)
        let r = UInt32(min(255, max(0, (ar + (br - ar) * tt).rounded())))
        let g = UInt32(min(255, max(0, (ag + (bg - ag) * tt).rounded())))
        let bl = UInt32(min(255, max(0, (ab + (bb - ab) * tt).rounded())))
        return (r << 16) | (g << 8) | bl
    }

    private static func makePalette(choice: ThemeChoice, systemDark: Bool, tone: StationTone) -> ThemePalette {
        let accent = choice.fixedAccentHex ?? tone.accentHex
        let semanticDark = (green: UInt32(0x62C38A), blue: UInt32(0x6EA9E2), cyan: UInt32(0x5FC9D6), gray: UInt32(0x8C939C), red: UInt32(0xE07A6E), toneGold: UInt32(0xF2C66D), toneBlue: UInt32(0x75C7E8), toneIce: UInt32(0x8BD8EF), orange: UInt32(0xFF9B4C))
        let semanticLight = (green: UInt32(0x1B7746), blue: UInt32(0x1D5FA3), cyan: UInt32(0x0D7482), gray: UInt32(0x646B76), red: UInt32(0xB03A2A), toneGold: UInt32(0xB07A1A), toneBlue: UInt32(0x1E76B0), toneIce: UInt32(0x178FA8), orange: UInt32(0xC2571A))

        // 1) 新年红金：独立节庆主题
        if choice == .newyear {
            return ThemePalette(
                choice: choice, isDark: true, isFestive: true,
                background: Color(hex: 0x8E1220),
                panel: Color(hex: 0x96182A),
                panelRaised: Color(hex: 0xA81E30),
                border: Color(hex: 0xE8C476, alpha: 0.38),
                borderStrong: Color(hex: 0xE8C476, alpha: 0.72),
                gold: Color(hex: 0xE8C476),
                goldSoft: Color(hex: 0xF5D99A),
                textPrimary: Color(hex: 0xFFF6E8),
                textSecondary: Color(hex: 0xF3D9B8),
                textMuted: Color(hex: 0xD9AE8E),
                green: Color(hex: 0x7FD69A),
                blue: Color(hex: 0x8FC7FF),
                cyan: Color(hex: 0x8FE3E3),
                gray: Color(hex: 0xC0A79A),
                red: Color(hex: 0xFF8A7A),
                toneGold: Color(hex: 0xFFD36A),
                toneBlue: Color(hex: 0x8FC7FF),
                toneIce: Color(hex: 0x8FE3E3),
                orange: Color(hex: 0xFFB05C),
                shadow: Color.clear,
                bannerText: "2027 · 新年快乐  一路平安 · 万事顺遂"
            )
        }

        // 2) 深色 / 旧五套固定站色（保留原深色站色底）
        if choice.isLegacyDarkPreset || choice == .dark || (choice == .system && systemDark) {
            let gold = mix(accent, 0xFFFFFF, choice.isLegacyDarkPreset ? 0.12 : 0.18)
            let goldSoft = mix(accent, 0xFFFFFF, choice.isLegacyDarkPreset ? 0.34 : 0.42)
            return ThemePalette(
                choice: choice, isDark: true, isFestive: false,
                background: Color(hex: 0x0B1118),
                panel: Color(hex: 0x141C26),
                panelRaised: Color(hex: 0x1A2431),
                border: Color(hex: accent, alpha: 0.24),
                borderStrong: Color(hex: gold, alpha: 0.52),
                gold: Color(hex: gold),
                goldSoft: Color(hex: goldSoft),
                textPrimary: Color(hex: 0xF1ECE1),
                textSecondary: Color(hex: 0xA3A9B1),
                textMuted: Color(hex: 0x7B828C),
                green: Color(hex: semanticDark.green),
                blue: Color(hex: semanticDark.blue),
                cyan: Color(hex: semanticDark.cyan),
                gray: Color(hex: semanticDark.gray),
                red: Color(hex: semanticDark.red),
                toneGold: Color(hex: semanticDark.toneGold),
                toneBlue: Color(hex: semanticDark.toneBlue),
                toneIce: Color(hex: semanticDark.toneIce),
                orange: Color(hex: semanticDark.orange),
                shadow: Color.clear,
                bannerText: nil
            )
        }

        // 3) 彩色：随站色相的高饱和柔和浅色底
        if choice == .color {
            let bg = tone.colorfulBackgroundHex
            let gold = mix(accent, 0x000000, 0.28)
            let goldSoft = mix(accent, 0x000000, 0.42)
            return ThemePalette(
                choice: choice, isDark: false, isFestive: false,
                background: Color(hex: bg),
                panel: Color(hex: mix(bg, 0xFFFFFF, 0.68)),
                panelRaised: Color(hex: mix(bg, 0xFFFFFF, 0.48)),
                border: Color(hex: mix(accent, bg, 0.45)),
                borderStrong: Color(hex: gold, alpha: 0.55),
                gold: Color(hex: gold),
                goldSoft: Color(hex: goldSoft),
                textPrimary: Color(hex: mix(accent, 0x111111, 0.82)),
                textSecondary: Color(hex: mix(accent, 0x222222, 0.58)),
                textMuted: Color(hex: mix(accent, bg, 0.30)),
                green: Color(hex: semanticLight.green),
                blue: Color(hex: semanticLight.blue),
                cyan: Color(hex: semanticLight.cyan),
                gray: Color(hex: semanticLight.gray),
                red: Color(hex: semanticLight.red),
                toneGold: Color(hex: mix(accent, 0x000000, 0.20)),
                toneBlue: Color(hex: semanticLight.toneBlue),
                toneIce: Color(hex: semanticLight.toneIce),
                orange: Color(hex: semanticLight.orange),
                shadow: Color.black.opacity(0.07),
                bannerText: nil
            )
        }

        // 4) 浅色（含 跟随系统 的浅色）
        let bg = tone.lightBackgroundHex
        let gold = mix(accent, 0x000000, 0.18)
        let goldSoft = mix(accent, 0x000000, 0.34)
        return ThemePalette(
            choice: choice, isDark: false, isFestive: false,
            background: Color(hex: bg),
            panel: Color(hex: 0xFFFFFF),
            panelRaised: Color(hex: mix(bg, 0xFFFFFF, 0.55)),
            border: Color(hex: mix(accent, bg, 0.78)),
            borderStrong: Color(hex: gold, alpha: 0.55),
            gold: Color(hex: gold),
            goldSoft: Color(hex: goldSoft),
            textPrimary: Color(hex: 0x17191C),
            textSecondary: Color(hex: 0x5C616B),
            textMuted: Color(hex: 0x808690),
            green: Color(hex: semanticLight.green),
            blue: Color(hex: semanticLight.blue),
            cyan: Color(hex: semanticLight.cyan),
            gray: Color(hex: semanticLight.gray),
            red: Color(hex: semanticLight.red),
            toneGold: Color(hex: semanticLight.toneGold),
            toneBlue: Color(hex: semanticLight.toneBlue),
            toneIce: Color(hex: semanticLight.toneIce),
            orange: Color(hex: semanticLight.orange),
            shadow: Color.black.opacity(0.07),
            bannerText: nil
        )
    }
}

// MARK: - 全局字号缩放：把 `.font(.appSystem(...))` 统一替换为 `.font(.appSystem(...))`

extension Font {
    static func appSystem(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let scale = ThemeManager.shared.fontScale
        let scaled = max(7, min(size * scale, size * 1.32))
        return .system(size: scaled, weight: weight, design: design)
    }
}

// MARK: - 跨板块「独立重置」通知

extension Notification.Name {
    static let resetTimetable = Notification.Name("stationscreen.reset.timetable")
    static let resetPosition = Notification.Name("stationscreen.reset.position")
    static let resetInfoBoard = Notification.Name("stationscreen.reset.infoboard")
}
