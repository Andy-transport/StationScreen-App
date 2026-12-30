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
                            infoRow("版本", "1.0.6 (7)")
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
                            infoRow("接口", "/api/screen/trains · /api/stations · /api/announcements/synthesize")
                            infoRow("车站目录", "\(store.directory.count) 站 · \(store.directory.sourceName)")
                            infoRow("ATS 例外", "仅对 39.106.52.177 开放 HTTP 明文")
                        }
                        section("01 车站语音播报") {
                            infoRow("自动播报", "本地按计划时刻推算：检票为开点前 20 分、催促为开点前 10 分、停止检票为开点前 5 分\n到站：终到按计划到点，过路车提前 10 分作到站预告")
                            infoRow("试听", "点 01 车站信息里的任意车次，弹出「{车次} 次播报试听」，可选 检票 / 到站 / 催促 / 停止检票 试听")
                            infoRow("音频", "云端 POST /api/announcements/synthesize 合成 WAV（需联网）；原生 AVAudioSession(.playback) + AVAudioPlayer 播放")
                            infoRow("非官方", "本地推算 · 非官方播音；不代表实际检票、正晚点或官方调度")
                        }
                        section("03 运行时刻 · 全国铁路运行图") {
                            infoRow("数据", "运行时拉取 \(APIClient.baseURLString)/site/rail_data.js（路路通离线线路包，约 3.4 MB，非官方、非实时），解析后缓存到本地 Caches/rail_data.js；不随 IPA 打包。离线时优先用缓存，首次离线且无缓存时回退本地演示推演")
                            infoRow("更新时间", "可用「刷新数据」重新拉取；线路选择支持按线名 / 站名搜索与 全部 / 高速 / 普速 / 可绘 筛选")
                            infoRow("运行图", "暗色画布：横轴沿底部为站序，右侧纵轴为时间（向下流动，24:00+ 表示跨零点次日）；每线合并时刻变体（末尾字母）后绘制 1000+ 列运行线")
                            infoRow("交互", "单指拖动平移 · 双指捏合缩放 1×–12×（10%–1200%）· 跟随 / 全景 / ＋ / －")
                            infoRow("已选列车", "点击运行线或在途圆点选中 · 状态（待发 / 候车 / 停站中 / 在途 / 已到达）· 停站时间线 · 模拟晚点 +10 分 / 恢复正点")
                            infoRow("虚拟时钟", "本板块独立 · 默认当天 08:10:00、1× · 1× / 10× / 60× / 300× · 暂停 / 播放 · 跳转到时刻")
                            infoRow("口径", "线路级别按线名关键字推断（非官方）；运行状态、在途圆点与模拟晚点都是本地按时刻表推算，不是实时列车位置")
                        }
                        section("04 列车位置") {
                            infoRow("独立副本", "四个板块各自独立存档、独立虚拟时钟，互不联动")
                            infoRow("虚拟时钟", "1× / 10× / 60× / 300× · 暂停 / 播放 · 跳转到时刻")
                            infoRow("卫星底图", "Esri World Imagery 公开 HTTPS 瓦片（需联网）· 拖动平移 / 双指缩放 / ＋ － 全览")
                            infoRow("署名", "Tiles © Esri — Source: Esri, Vantor, Earthstar Geographics, and the GIS User Community")
                        }
                        section("免责声明") {
                            Text("仅限个人侧载 · 非官方数据。01 / 02 车次来自 12306 微信小程序「车站大屏」接口的非官方代理，不是铁路官方授权实时数据；不提供正晚点与检票口，接口缺失字段显示「—」。车站大屏的上行 / 下行按车次号末位奇偶推断，检票 / 候车按计划开点本地推断，均仅供参考。01 车站信息里的「车站语音播报」为本地按计划时刻推算的辅助播报：检票 / 催促 / 停止检票分别为开点前 20 / 10 / 5 分，到站为计划到点（过路车提前 10 分预告）；音频由服务器 /api/announcements/synthesize 接口拼接预录素材（需联网），非铁路官方播音，也不代表实际检票或正晚点。03 运行时刻为全国铁路运行图：线路、站序、公里数与车次停站时刻来自运行时拉取的路路通离线线路包（/site/rail_data.js，非官方、非实时），缓存于本地 Caches/rail_data.js；运行状态、在途圆点与「模拟晚点」都是本地按时刻表推算，不是实时列车位置，也不与大屏真实车次联动，只改动当前板块的副本；首次离线且无缓存时回退本地演示推演。04 列车位置为本地演示推演：演示时刻表 + 虚拟时钟，不是真实列车时刻或位置，也不与大屏的真实车次联动；「模拟晚点」只改动当前板块的副本。卫星底图仅使用公开影像（Esri World Imagery，需联网）作为可拖动背景，站点为近似演示坐标，连线为站点间直线示意，不代表实际铁路走向，列车标记仍为本地推演，非真实列车定位。")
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
