import SwiftUI

/// 设置 / 关于面板：外观（跟随系统 / 深色 / 浅色）、刷新间隔、服务器地址与免责声明。
struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage(SplashIntroView.storageKey) private var showSplash = true

    private var appearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        section("外观") {
                            Picker("显示模式", selection: $appearanceRaw) {
                                ForEach(AppearanceMode.allCases) { mode in
                                    Text(mode.label).tag(mode.rawValue)
                                }
                            }
                            .pickerStyle(.segmented)
                            .tint(Theme.gold)
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: appearance.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.gold)
                                    .padding(.top, 1)
                                Text(appearance.footnote)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        section("启动动画") {
                            Toggle(isOn: $showSplash) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("启动动画（550W 片头）")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("冷启动时播放约 3.4 秒的「550W 站务推演」概念片头，播放期间可随时点「跳过片头」直接进入。")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .toggleStyle(SwitchToggleStyle(tint: Theme.gold))
                            .accessibilityIdentifier("showSplashToggle")
                        }
                        section("关于本应用") {
                            infoRow("名称", "车站信息屏")
                            infoRow("版本", "1.0.3 (4)")
                            infoRow("Bundle ID", "com.andy.stationscreenapp")
                            infoRow("最低系统", "iOS 17.0")
                        }
                        section("数据与刷新") {
                            infoRow("自动刷新", "45 秒（与服务端缓存 TTL 一致）")
                            infoRow("失败重试", "12 秒")
                            infoRow("车站大屏", "每侧最多 40 条 · 每页 14 条 · 20 秒自动翻页")
                            infoRow("检票 / 候车", "开点前 ≤15 分钟显示「检票」，>15 分钟显示「候车」（本地推断）")
                        }
                        section("服务器") {
                            Text(APIClient.baseURLString)
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(Theme.gold)
                                .textSelection(.enabled)
                            infoRow("接口", "/api/screen/trains · /api/stations")
                            infoRow("车站目录", "\(store.directory.count) 站 · \(store.directory.sourceName)")
                            infoRow("ATS 例外", "仅对 39.106.52.177 开放 HTTP 明文")
                        }
                        section("免责声明") {
                            Text("仅限个人侧载 · 非官方数据。车次来自 12306 微信小程序「车站大屏」接口的非官方代理，不是铁路官方授权实时数据；不提供正晚点与检票口，接口缺失字段显示「—」。车站大屏的上行 / 下行按车次号末位奇偶推断，检票 / 候车按计划开点本地推断，均仅供参考。")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("设置与关于")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("完成")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .selected))
                }
            }
            .toolbarBackground(Theme.panel, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                content()
            }
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textMuted)
                .frame(width: 76, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
