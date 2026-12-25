import SwiftUI

@main
struct StationScreenApp: App {
    @StateObject private var store = AppStore()
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                // 默认跟随系统外观；可在「设置 → 外观」手动切换 跟随系统 / 深色 / 浅色。
                .preferredColorScheme(AppearanceMode(rawValue: appearanceRaw)?.colorScheme)
        }
    }
}
