import SwiftUI

/// 暗金视觉主题：黑曜石底色 + 暖金强调色（#0B0D10 / #14171C / #D8B36A）。
enum Theme {
    static let background = Color(hex: 0x0B0D10)
    static let panel = Color(hex: 0x14171C)
    static let panelRaised = Color(hex: 0x1A1E25)
    static let border = Color(hex: 0xD8B36A, alpha: 0.20)
    static let borderStrong = Color(hex: 0xD8B36A, alpha: 0.48)
    static let gold = Color(hex: 0xD8B36A)
    static let goldSoft = Color(hex: 0xE8CF99)
    static let textPrimary = Color(hex: 0xF1ECE1)
    static let textSecondary = Color(hex: 0xA3A9B1)
    static let textMuted = Color(hex: 0x71777F)
    static let green = Color(hex: 0x62C38A)
    static let blue = Color(hex: 0x6EA9E2)
    static let cyan = Color(hex: 0x5FC9D6)
    static let gray = Color(hex: 0x8C939C)
    static let red = Color(hex: 0xE07A6E)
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
}

/// 统一的暗色面板容器。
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
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}
