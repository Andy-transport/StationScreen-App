import SwiftUI

@main
struct StationScreenApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var voice = VoiceService()
    @StateObject private var alerts = AlertsStore()
    @StateObject private var theme = ThemeManager.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(voice)
                .environmentObject(alerts)
                .environmentObject(theme)
                // 11 套主题配色：跟随系统 / 浅色 / 深色 / 彩色 / 新年红金 / 固定站色。
                .preferredColorScheme(theme.preferredScheme)
                // 「减少动效」开关：关闭非必要动画（不影响功能）。
                .transaction { transaction in
                    if theme.reduceMotion {
                        transaction.disablesAnimations = true
                    }
                }
        }
    }
}
