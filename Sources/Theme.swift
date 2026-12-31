import SwiftUI
import UIKit

/// 自适应主题色（由 ThemeManager 的 11 套配色实时解析）：
/// - 跟随系统 / 浅色：暖色浅底 + 站色强调；
/// - 深色 / 随站（旧）/ 旧五套固定站色：深色底 + 站色强调；
/// - 彩色：随站色相的高饱和柔和浅色底；
/// - 新年红金：独立节庆红金主题。
enum Theme {
    static var background: Color { ThemeManager.shared.palette.background }
    static var panel: Color { ThemeManager.shared.palette.panel }
    static var panelRaised: Color { ThemeManager.shared.palette.panelRaised }
    static var border: Color { ThemeManager.shared.palette.border }
    static var borderStrong: Color { ThemeManager.shared.palette.borderStrong }
    static var gold: Color { ThemeManager.shared.palette.gold }
    static var goldSoft: Color { ThemeManager.shared.palette.goldSoft }
    static var textPrimary: Color { ThemeManager.shared.palette.textPrimary }
    static var textSecondary: Color { ThemeManager.shared.palette.textSecondary }
    static var textMuted: Color { ThemeManager.shared.palette.textMuted }
    static var green: Color { ThemeManager.shared.palette.green }
    static var blue: Color { ThemeManager.shared.palette.blue }
    static var cyan: Color { ThemeManager.shared.palette.cyan }
    static var gray: Color { ThemeManager.shared.palette.gray }
    static var red: Color { ThemeManager.shared.palette.red }
    static var toneGold: Color { ThemeManager.shared.palette.toneGold }
    static var toneBlue: Color { ThemeManager.shared.palette.toneBlue }
    static var toneIce: Color { ThemeManager.shared.palette.toneIce }
    static var orange: Color { ThemeManager.shared.palette.orange }
    static var shadow: Color { ThemeManager.shared.palette.shadow }
    static var bannerText: String? { ThemeManager.shared.palette.bannerText }
    static var isDark: Bool { ThemeManager.shared.palette.isDark }
    static var isFestive: Bool { ThemeManager.shared.palette.isFestive }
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

/// 统一的自适应面板容器（浅色：白底 + 描边 + 轻柔投影；深色：黑曜石底 + 暖金描边）。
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
                    .fill(
                        Theme.isFestive
                            ? AnyShapeStyle(LinearGradient(colors: [Theme.panelRaised.opacity(0.72), Theme.panel.opacity(0.92)], startPoint: .top, endPoint: .bottom))
                            : AnyShapeStyle(Theme.panel)
                    )
                    .shadow(color: Theme.shadow, radius: 5, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

/// 全局背景：新年红金主题为深红渐变 + 顶部金色微光（对齐网页版），其余主题为纯色底。
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            if Theme.isFestive {
                LinearGradient(
                    colors: [Color(hex: 0xA31626), Color(hex: 0x7E0E1C), Color(hex: 0x5E0A16)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [Color(hex: 0xE8C476).opacity(0.16), Color.clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 420
                )
            }
        }
        .ignoresSafeArea()
    }
}
