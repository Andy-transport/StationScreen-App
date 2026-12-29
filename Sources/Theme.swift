import SwiftUI
import UIKit

/// 显示外观选项：默认跟随系统（浅色 / 深色自动切换）。
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case dark
    case light

    static let storageKey = "stationscreen.appearance"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "深色"
        case .light: return "浅色"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        }
    }

    /// nil 表示跟随系统外观。
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }

    var footnote: String {
        switch self {
        case .system: return "跟随 iPhone 的外观，自动切换浅色 / 深色主题。"
        case .dark: return "固定使用黑曜石 + 暖金深色主题。"
        case .light: return "固定使用暖象牙白 + 铜金浅色主题。"
        }
    }
}

/// 自适应双主题：
/// - 深色（.dark）：沿用黑曜石 + 暖金（#0B0D10 / #14171C / #D8B36A）。
/// - 浅色（.light）：暖象牙白 + 铜金（#F5F3EE / #FFFFFF / #9A7228）。
enum Theme {
    static let background = Color(light: 0xF5F3EE, dark: 0x0B0D10)
    static let panel = Color(light: 0xFFFFFF, dark: 0x14171C)
    static let panelRaised = Color(light: 0xFAF8F2, dark: 0x1A1E25)
    static let border = Color(light: 0xE4DED0, dark: 0xD8B36A, lightAlpha: 1.0, darkAlpha: 0.20)
    static let borderStrong = Color(light: 0x9A7228, dark: 0xD8B36A, lightAlpha: 0.50, darkAlpha: 0.48)
    static let gold = Color(light: 0x9A7228, dark: 0xD8B36A)
    static let goldSoft = Color(light: 0x7A5818, dark: 0xE8CF99)
    static let textPrimary = Color(light: 0x17191C, dark: 0xF1ECE1)
    static let textSecondary = Color(light: 0x5C616B, dark: 0xA3A9B1)
    static let textMuted = Color(light: 0x808690, dark: 0x71777F)
    static let green = Color(light: 0x1B7746, dark: 0x62C38A)
    static let blue = Color(light: 0x1D5FA3, dark: 0x6EA9E2)
    static let cyan = Color(light: 0x0D7482, dark: 0x5FC9D6)
    static let gray = Color(light: 0x646B76, dark: 0x8C939C)
    static let red = Color(light: 0xB03A2A, dark: 0xE07A6E)
    /// 03 / 04 本地推演配色：暖金（下行）、冰蓝（上行）、环线冰青、推演晚点橙。
    static let toneGold = Color(light: 0xB07A1A, dark: 0xF2C66D)
    static let toneBlue = Color(light: 0x1E76B0, dark: 0x75C7E8)
    static let toneIce = Color(light: 0x178FA8, dark: 0x8BD8EF)
    static let orange = Color(light: 0xC2571A, dark: 0xFF9B4C)
    /// 浅色卡片的轻柔投影；深色保持无投影。
    static let shadow = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.clear
            : UIColor.black.withAlphaComponent(0.07)
    })
    static let corner: CGFloat = 14
    static let contentMaxWidth: CGFloat = 1100
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// 动态颜色：按系统外观在浅色 / 深色两个十六进制色值之间自动切换。
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: CGFloat(alpha)
            )
        })
    }
}

/// 统一的自适应面板容器（浅色：白底 + 米金描边 + 轻柔投影；深色：黑曜石底 + 暖金描边）。
struct Panel<Content: View>: View {
    let padding: CGFloat
    let content: () -> Content

    init(padding: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.panel)
                    .shadow(color: Theme.shadow, radius: 5, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}
