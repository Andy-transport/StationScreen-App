import SwiftUI
import Combine
import UIKit

// MARK: - 设置与关于（顶部栏右上角齿轮打开）
// Apple Form(.insetGrouped) 质感的专业设置页：外观与 11 套主题配色 / 字号与动效 /
// 广播与预警偏好 / 离线数据与缓存 / 各板块独立重置 / 关于与数据边界。

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var alerts: AlertsStore

    @AppStorage(SplashIntroView.storageKey) private var showSplash = true
    @AppStorage(SettingsView.toneKey) private var departureTone = "normal"

    @State private var railSummary = RailDataRepository.cacheSummary()
    @State private var geoSummary = RailGeoRepository.cacheSummary()
    @State private var refreshingRail = false
    @State private var refreshingGeo = false
    @State private var refreshMessage = ""
    @State private var pendingReset: ResetKind?
    @State private var resetFeedback = ""
    @State private var showPrivacy = false
    @State private var showLegal = false

    static let toneKey = "stationscreen.voiceTone"

    private let themeColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    enum ResetKind: String, Identifiable {
        case info, board, timetable, position, alerts

        var id: String { rawValue }

        var title: String {
            switch self {
            case .info: return "重置 01 车站信息"
            case .board: return "重置 02 车站大屏"
            case .timetable: return "重置 03 运行时刻"
            case .position: return "重置 04 列车位置"
            case .alerts: return "重置 05 列车预警"
            }
        }

        var note: String {
            switch self {
            case .info: return "搜索与筛选（全部 / 始发 / 终到 / 经停、隐藏已发）回到默认，并回到北京丰台"
            case .board: return "上下行方向回到上行，翻页锚点归零"
            case .timetable: return "选中线路 / 车次、缩放、跟随、模拟晚点与虚拟时钟"
            case .position: return "演示线路、选中车次、晚点、底图模式与虚拟时钟"
            case .alerts: return "预警阈值恢复 5 km、清除本机定位并关闭后台监测"
            }
        }
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                AppTopBar(showsStationSwitch: false, modeOverride: .settings)
                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)
                Form {
                    themeSection
                        .listRowBackground(Theme.panel.opacity(0.55))
                        .listRowSeparatorTint(Theme.border)
                    preferenceSection
                        .listRowBackground(Theme.panel.opacity(0.55))
                        .listRowSeparatorTint(Theme.border)
                    cacheSection
                        .listRowBackground(Theme.panel.opacity(0.55))
                        .listRowSeparatorTint(Theme.border)
                    resetSection
                        .listRowBackground(Theme.panel.opacity(0.55))
                        .listRowSeparatorTint(Theme.border)
                    aboutSection
                        .listRowBackground(Theme.panel.opacity(0.55))
                        .listRowSeparatorTint(Theme.border)
                    Section {
                        Color.clear
                            .frame(height: 84)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Color.clear)
            }
        }
        .onAppear { reloadSummaries() }
        .sheet(isPresented: $showPrivacy) {
            PrivacyPolicyView()
                .presentationBackground { AppBackground() }
        }
        .sheet(isPresented: $showLegal) {
            LegalNoticeView()
                .presentationBackground { AppBackground() }
        }
        .onChange(of: alerts.preparedVersion) { _, _ in reloadSummaries() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            reloadSummaries()
        }
        .confirmationDialog(
            "确认重置",
            isPresented: Binding(
                get: { pendingReset != nil },
                set: { if !$0 { pendingReset = nil } }
            ),
            presenting: pendingReset
        ) { kind in
            Button("确认重置", role: .destructive) {
                performReset(kind)
                pendingReset = nil
            }
            Button("取消", role: .cancel) { pendingReset = nil }
        } message: { kind in
            Text("将\(kind.title)：\(kind.note)。只影响该板块，其他板块不受影响。")
        }
    }

    // MARK: - 外观与配色

    private var themeSection: some View {
        Section {
            LazyVGrid(columns: themeColumns, spacing: 8) {
                ForEach(ThemeChoice.allCases) { choice in
                    themeCell(choice)
                }
            }
            .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 2) {
                Text("当前主题：\(theme.choice.title)")
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(theme.choice.summary)
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if theme.choice == .newyear {
                Toggle(isOn: Binding(get: { theme.bannerEnabled }, set: { theme.bannerEnabled = $0 })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("顶部新年祝福条")
                            .font(.appSystem(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("「新年红金」主题下在顶部显示细窄的红金祝福条。")
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .toggleStyle(SwitchToggleStyle(tint: Theme.gold))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("界面字号")
                        .font(.appSystem(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(theme.fontScaleLabel)
                        .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                }
                Slider(
                    value: Binding(
                        get: { Double(theme.fontScale) },
                        set: { theme.setFontScale(CGFloat($0)) }
                    ),
                    in: 0.9...1.3,
                    step: 0.02
                )
                .tint(Theme.gold)
                .accessibilityLabel("界面字号")
                Text("0.9×–1.3× 全 App 生效；调大后适合远距离查看大屏参考样式。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Toggle(isOn: Binding(get: { theme.reduceMotion }, set: { theme.reduceMotion = $0 })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("减少动效")
                        .font(.appSystem(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("关闭轮播淡入、过渡等非必要动画；不影响功能开关与数据刷新。")
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toggleStyle(SwitchToggleStyle(tint: Theme.gold))

            Toggle(isOn: $showSplash) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启动动画（550W 片头）")
                        .font(.appSystem(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("冷启动时播放约 3.4 秒的「550W 站务推演」概念片头，播放期间可随时点「跳过片头」直接进入。")
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toggleStyle(SwitchToggleStyle(tint: Theme.gold))
            .accessibilityIdentifier("showSplashToggle")
        } header: {
            sectionHeader("外观与配色")
        } footer: {
            Text("「新年红金」为默认满屏深红；「跟随系统」按系统的浅色 / 深色偏好切换；「浅色」「深色」固定明暗，「彩色」是随站色相的高饱和柔和浅色底，这些都随当前车站取站色（北京丰台 = 丰台金黄，哈尔滨 = 冰城青蓝，其余车站按城市固定取铁路蓝 / 夜间暗红 / 京张绿）。「新年红金」是独立节庆主题：全 App 切换为喜庆红金，顶部可显示新年祝福条，不随站色变化。「随站（旧）」与旧五套「丰台金黄 / 冰城青蓝 / 铁路蓝 / 夜间暗红 / 京张绿」保留原深色站色底。所有主题只是界面配色，不改动车次数据；选择实时生效并保存在本机（stationscreen.theme）。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textMuted)
        }
    }

    private func themeCell(_ choice: ThemeChoice) -> some View {
        let selected = theme.choice == choice
        let colors = choice.swatch.colors.map { Color(hex: $0) }
        return Button {
            theme.setChoice(choice)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    if colors.count <= 1 {
                        Circle().fill(colors.first ?? Theme.gold)
                    } else {
                        Circle().fill(
                            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    }
                    Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 1)
                    if selected {
                        Circle()
                            .fill(Color.black.opacity(0.35))
                            .frame(width: 22, height: 22)
                        Image(systemName: "checkmark")
                            .font(.appSystem(size: 11, weight: .bold))
                            .foregroundStyle(Color.white)
                    }
                }
                .frame(width: 26, height: 26)
                Text(choice.title)
                    .font(.appSystem(size: 11, weight: .semibold))
                    .foregroundStyle(selected ? Theme.goldSoft : Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 2)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Theme.gold.opacity(0.14) : Theme.panelRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Theme.gold : Theme.border.opacity(0.7), lineWidth: selected ? 1.6 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("主题：\(choice.title)")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : [.isButton])
    }

    // MARK: - 广播与预警偏好

    private var preferenceSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("发车提醒提示音")
                    .font(.appSystem(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Picker("发车提醒提示音档位", selection: $departureTone) {
                    Text("正常广播提示音").tag("normal")
                    Text("发车铃（仅前置）").tag("bell")
                    Text("关闭提示音").tag("off")
                }
                .pickerStyle(.segmented)
                .tint(Theme.gold)
                .labelsHidden()
                Text(departureToneNote(departureTone))
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                store.setMode(.alerts)
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("预警阈值与后台监测")
                            .font(.appSystem(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("阈值 \(alerts.warnText) km · \(alerts.locStatus == .ok ? "已定位" : alerts.locStatus.label) · 后台监测：\(alerts.monitorStatusText)")
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Text("前往 05 列车预警")
                        .font(.appSystem(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.goldSoft)
                    Image(systemName: "chevron.right")
                        .font(.appSystem(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("切换到 05 列车预警板块")
        } header: {
            sectionHeader("广播与预警偏好")
        } footer: {
            Text("提示音档位仅作用于「准备开车 / 发车提醒」场景，选择保存在本机（stationscreen.voiceTone）；iOS 当前播报场景（检票 / 到站 / 催促 / 停止检票）仍沿用正常提示音。预警阈值默认 5 km，只持久化阈值偏好；本机坐标仅内存，不写存档。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textMuted)
        }
    }

    private func departureToneNote(_ tone: String) -> String {
        switch tone {
        case "bell": return "仅前置叠加包「准备开车（站台）/ 发车铃」原声，不加结束提醒音。"
        case "off": return "不加任何提示音，只播放预录人声拼接。"
        default: return "开始 + 结束提醒音，与旧播报一致。"
        }
    }

    // MARK: - 离线数据与缓存

    private var cacheSection: some View {
        Section {
            cacheRow(
                title: "线路离线包 rail_data.js",
                summary: railSummary,
                endpoint: "\(APIClient.baseURLString)/site/rail_data.js"
            )
            cacheRow(
                title: "站坐标包 rail_geo_data.js",
                summary: geoSummary,
                endpoint: "\(APIClient.baseURLString)/site/rail_geo_data.js"
            )
            HStack(spacing: 8) {
                Button {
                    refreshRailCache()
                } label: {
                    HStack(spacing: 4) {
                        if refreshingRail {
                            ProgressView().controlSize(.small).tint(Theme.goldSoft)
                        }
                        Text("刷新离线数据")
                            .font(.appSystem(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .primary))
                .disabled(refreshingRail || refreshingGeo)

                Button {
                    refreshGeoCache()
                } label: {
                    HStack(spacing: 4) {
                        if refreshingGeo {
                            ProgressView().controlSize(.small).tint(Theme.goldSoft)
                        }
                        Text("刷新站坐标")
                            .font(.appSystem(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                .disabled(refreshingRail || refreshingGeo)
            }
            if !refreshMessage.isEmpty {
                Text(refreshMessage)
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            sectionHeader("离线数据与缓存")
        } footer: {
            Text("两个离线包都在运行时从服务器拉取并缓存到本地 Caches/，不随 IPA 打包。03 运行时刻 / 05 列车预警共用 rail_data.js；05 另需 rail_geo_data.js（只解析 RAIL_GEO_META 与 RAIL_STATION_GEO）。刷新失败时保留旧缓存并提示。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textMuted)
        }
    }

    private func cacheRow(title: String, summary: OfflineFileSummary, endpoint: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.appSystem(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 4)
                MicroBadge(text: summary.exists ? "已缓存" : "未缓存", color: summary.exists ? Theme.green : Theme.gray)
            }
            Text("大小 \(summary.sizeText) · 版本 \(summary.version)")
                .font(.appSystem(size: 11, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("构建时间 \(summary.builtAt) · \(summary.detail)")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(endpoint)
                .font(.appSystem(size: 10, design: .monospaced))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.vertical, 2)
    }

    private func reloadSummaries() {
        railSummary = RailDataRepository.cacheSummary()
        geoSummary = RailGeoRepository.cacheSummary()
    }

    private func refreshRailCache() {
        if refreshingRail { return }
        refreshingRail = true
        refreshMessage = ""
        Task { @MainActor in
            do {
                _ = try await RailDataRepository.refreshCache()
                railSummary = RailDataRepository.cacheSummary()
                refreshMessage = "线路离线包 rail_data.js 已刷新（\(railSummary.sizeText)）。03 / 05 页面内点刷新即可重新载入。"
            } catch {
                let message = (error as? RailDataError)?.errorDescription ?? (error as? RailGeoError)?.errorDescription ?? error.localizedDescription
                refreshMessage = "线路离线包刷新失败：\(message)（已保留旧缓存）"
            }
            refreshingRail = false
        }
    }

    private func refreshGeoCache() {
        if refreshingGeo { return }
        refreshingGeo = true
        refreshMessage = ""
        Task { @MainActor in
            do {
                _ = try await RailGeoRepository.refreshCache()
                geoSummary = RailGeoRepository.cacheSummary()
                refreshMessage = "站坐标包 rail_geo_data.js 已刷新（\(geoSummary.sizeText)）。05 列车预警点「刷新站坐标」即可重新载入。"
            } catch {
                let message = (error as? RailGeoError)?.errorDescription ?? error.localizedDescription
                refreshMessage = "站坐标包刷新失败：\(message)（已保留旧缓存）"
            }
            refreshingGeo = false
        }
    }

    // MARK: - 各板块独立重置

    private var resetSection: some View {
        Section {
            ForEach([ResetKind.info, .board, .timetable, .position, .alerts]) { kind in
                Button {
                    pendingReset = kind
                } label: {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title)
                                .font(.appSystem(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(kind.note)
                                .font(.appSystem(size: 11))
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.counterclockwise")
                            .font(.appSystem(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.red)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(kind.title)，点击后需二次确认")
            }
            if !resetFeedback.isEmpty {
                Text(resetFeedback)
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            sectionHeader("各板块独立重置")
        } footer: {
            Text("每个板块各自独立存档、互不联动；点击后会弹出二次确认，确认后只重置该板块的本地偏好与推演状态，不会删除已缓存的离线数据。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textMuted)
        }
    }

    private func performReset(_ kind: ResetKind) {
        switch kind {
        case .info:
            store.resetInfo()
        case .board:
            store.resetBoard()
        case .timetable:
            UserDefaults.standard.removeObject(forKey: RailTimetableStore.storageKey)
            NotificationCenter.default.post(name: .resetTimetable, object: nil)
        case .position:
            NotificationCenter.default.post(name: .resetPosition, object: nil)
        case .alerts:
            alerts.resetAll()
        }
        resetFeedback = "已重置：\(kind.title)（仅该板块）。"
    }

    // MARK: - 关于与数据边界

    private var aboutSection: some View {
        Section {
            infoRow("名称", "知轨")
            infoRow("版本", "1.0.7 (8)")
            infoRow("Bundle ID", "com.andy.stationscreenapp")
            infoRow("最低系统", "iOS 17.0")
            infoRow("底栏", "系统原生底栏：信息 / 大屏 / 时刻 / 位置 / 预警；设置在顶部栏右上角齿轮")
            infoRow("主题", "11 套主题配色（跟随系统 / 彩色 / 新年红金 / 浅色 / 深色 / 随站（旧）/ 丰台金黄 / 冰城青蓝 / 铁路蓝 / 夜间暗红 / 京张绿）")
            infoRow("01 / 02 数据", "12306 车站大屏（微信小程序接口的非官方代理），不含正晚点、检票口缺失显示「—」")
            infoRow("03 运行时刻", "运行时拉取 \(APIClient.baseURLString)/site/rail_data.js（路路通离线线路包，非官方、非实时），缓存到 Caches/rail_data.js；虚拟时钟为本地推演")
            infoRow("04 列车位置", "本地演示推演（演示时刻表 + 虚拟时钟）；卫星底图 Esri World Imagery（需联网）")
            infoRow("05 列车预警", "全国离线时刻 rail_data.js × 站坐标 rail_geo_data.js（OSM @railroute-ts/china，ODbL-1.0），缺站按线路站序估算补全；本机定位来自 CoreLocation，仅存内存、不上传服务器")
            infoRow("卫星底图", "Esri World Imagery（HTTPS）：Tiles © Esri — Source: Esri, Vantor, Earthstar Geographics, and the GIS User Community")
            Button {
                showPrivacy = true
            } label: {
                linkRow(title: "隐私政策", subtitle: "定位仅本机内存 · 不上传 · 本地存储与网络请求说明")
            }
            .buttonStyle(.plain)
            .accessibilityHint("打开原生隐私政策详情页")
            Button {
                showLegal = true
            } label: {
                linkRow(title: "法律声明与许可证明", subtitle: "版权归属 · 非官方声明 · 数据估算免责 · OSM / Esri 署名")
            }
            .buttonStyle(.plain)
            .accessibilityHint("打开原生法律声明与许可证明详情页")
            VStack(alignment: .leading, spacing: 4) {
                Text("诚实边界与免责声明")
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                Text("仅限个人侧载 · 非官方数据。知轨为独立个人项目，与国铁集团、12306 官方无任何关联。时刻来自路路通离线包，没有开行日期校验，不代表当日实际开行，也不反映临时停运 / 加开 / 调度调整；已知站坐标来自 OSM 公开近似数据（@railroute-ts/china，ODbL-1.0），不是精确线路走向；本机坐标是设备软件定位（需授权、可能误差数百米到数公里），不是官方定位；缺站坐标按线路站序估算补全，估算非实测、非官方；列车位置、速度、里程、区间均为按当前北京时间线性插值估算，不是实时列车位置，非官方、非保证。机车 / 车底、配属离线数据无字段，显示「—」，不编造。卫星底图仅使用公开影像（Esri World Imagery，需联网）作为可拖动背景，全国铁路线为虚拟示意，非实测轨迹。01 / 02 车次来自 12306 微信小程序「车站大屏」接口的非官方代理，不是铁路官方授权实时数据。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)
            VStack(alignment: .center, spacing: 3) {
                Text("知轨 版权所有")
                    .font(.appSystem(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("Copyright © 2026-2027 RailMind. All rights reserved.")
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
            .padding(.top, 6)
            .padding(.bottom, 4)
        } header: {
            sectionHeader("关于与数据边界")
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.appSystem(size: 12, weight: .semibold))
            .foregroundStyle(Theme.gold)
    }

    private func linkRow(title: String, subtitle: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.appSystem(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.goldSoft)
                Text(subtitle)
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.appSystem(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
        }
        .contentShape(Rectangle())
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textMuted)
                .frame(width: 84, alignment: .leading)
            Text(value)
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
