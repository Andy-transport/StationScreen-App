import SwiftUI
import Combine

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var voice: VoiceService
    @EnvironmentObject private var alerts: AlertsStore
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    /// 「启动动画（550W 片头）」开关（默认开启，可在 设置 → 启动动画 关闭）。
    @AppStorage(SplashIntroView.storageKey) private var showSplashEnabled = true
    @State private var splashActive = false
    @State private var didStartSplash = false
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// 底栏选择与 `store.mode` 双向同步；切到「车站大屏」时重置翻页锚点。
    private var tabSelection: Binding<AppStore.Mode> {
        Binding(
            get: { store.mode },
            set: { newValue in
                if newValue != store.mode {
                    store.setMode(newValue)
                }
            }
        )
    }

    var body: some View {
        ZStack {
            // 系统原生底栏：5 个标签（信息 / 大屏 / 时刻 / 位置 / 预警），
            // 设置不在底栏，改走各页顶部栏右上角齿轮。选中色沿用原底栏金色。
            TabView(selection: tabSelection) {
                ForEach(AppStore.Mode.tabModes) { mode in
                    pageView(mode)
                        .tabItem {
                            Label(mode.tabTitle, systemImage: mode.tabIcon)
                        }
                        .tag(mode)
                }
            }
            .tint(Theme.goldSoft)
            .safeAreaInset(edge: .top, spacing: 0) {
                if let banner = theme.palette.bannerText, theme.bannerEnabled {
                    NewYearBanner(text: banner)
                }
            }
            .onReceive(ticker) { date in
                store.tick(date)
                alerts.tick(date)
                if store.mode == .info {
                    voice.tick(now: date, payload: store.currentSlot.payload, stationId: store.selectedStationID)
                }
            }
            .onAppear {
                store.start()
                theme.setSystemDark(colorScheme == .dark)
                theme.setStation(id: store.currentStation.id, name: store.currentStation.name)
                startSplashIfNeeded()
            }
            .onChange(of: colorScheme) { _, newValue in
                theme.setSystemDark(newValue == .dark)
            }
            .onChange(of: store.mode) { oldMode, newMode in
                if newMode == .alerts { alerts.activate() }
                if oldMode == .alerts && newMode != .alerts && !alerts.monitorEnabled {
                    alerts.clearLocationOnLeave()
                }
            }
            .onChange(of: store.currentStation.id) { _, _ in
                theme.setStation(id: store.currentStation.id, name: store.currentStation.name)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.tick(Date())
                    Task { await store.refreshTrains(force: false) }
                    alerts.handleForeground()
                }
            }
            .sheet(isPresented: $store.showPicker) {
                StationPickerView()
                    .environmentObject(store)
            }
            // 设置：顶部栏右上角齿轮打开，仍是原设置页面。
            .sheet(isPresented: $store.showSettings) {
                SettingsView()
                    .environmentObject(store)
                    .environmentObject(voice)
                    .environmentObject(alerts)
                    .environmentObject(theme)
            }
            // 片头播放期间主界面仍在后台加载数据（store.start() / 定时器照常运行），但暂不响应点击。
            .allowsHitTesting(!splashActive)
            .accessibilityHidden(splashActive)

            if splashActive {
                SplashIntroView {
                    splashActive = false
                }
                .zIndex(10)
            }
        }
    }

    @ViewBuilder
    private func pageView(_ mode: AppStore.Mode) -> some View {
        switch mode {
        case .info:
            TabScaffold { StationInfoView() }
        case .board:
            TabScaffold { ShowBoardView() }
        case .timetable:
            TabScaffold(showsStationSwitch: false) { TimetableView() }
        case .position:
            TabScaffold(showsStationSwitch: false) { PositionView() }
        case .alerts:
            TabScaffold(showsStationSwitch: false) { AlertsView() }
        case .settings:
            SettingsView()
        }
    }

    /// 冷启动时播放一次「550W 站务推演」片头（可在 设置 → 启动动画 关闭）。
    private func startSplashIfNeeded() {
        guard !didStartSplash else { return }
        didStartSplash = true
        if showSplashEnabled {
            splashActive = true
        }
    }
}

/// 「新年红金」主题顶部的细窄新年祝福条。
struct NewYearBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.appSystem(size: 10, weight: .semibold))
            Text(text)
                .font(.appSystem(size: 11, weight: .semibold))
                .tracking(1.4)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Image(systemName: "sparkles")
                .font(.appSystem(size: 10, weight: .semibold))
        }
        .foregroundStyle(Color(hex: 0xFFF3D0))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xB91C1C), Color(hex: 0xD4A017), Color(hex: 0xB91C1C)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(hex: 0xFFD36A).opacity(0.65))
                .frame(height: 1)
        }
        .accessibilityLabel("新年祝福：\(text)")
    }
}

/// 底栏标签页共用的滚动骨架：顶部栏（标题 + 实时北京时间 + 设置 + 车站快捷切换）随内容一起滚动，
/// 内容可滚到原生底栏下方，各页底部留有充足留白。
/// 03 运行时刻 / 04 列车位置 / 05 列车预警使用各自独立的 北京丰台 / 哈尔滨站 切换（showsStationSwitch = false），
/// 顶部栏不再显示 01 / 02 的全国车站切换条，也不启用下拉刷新。
struct TabScaffold<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    private let showsStationSwitch: Bool
    private let content: () -> Content

    init(showsStationSwitch: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.showsStationSwitch = showsStationSwitch
        self.content = content
    }

    private var scrollBody: some View {
        ScrollView {
            VStack(spacing: 0) {
                AppTopBar(showsStationSwitch: showsStationSwitch)
                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)
                content()
            }
        }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if showsStationSwitch {
                scrollBody
                    .refreshable {
                        await store.refreshTrains(force: true)
                    }
            } else {
                scrollBody
            }
        }
    }
}

/// 顶部栏：编号标题 + 实时北京时间 + 右上角设置齿轮 + 车站快捷切换。
/// `modeOverride` 供设置页（齿轮弹出）显示「设置与关于」标题，底栏选中态不受影响。
struct AppTopBar: View {
    @EnvironmentObject private var store: AppStore
    var showsStationSwitch: Bool = true
    var modeOverride: AppStore.Mode? = nil

    private var mode: AppStore.Mode { modeOverride ?? store.mode }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.eyebrow)
                        .font(.appSystem(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(Theme.gold)
                    Text(mode.title)
                        .font(.appSystem(size: 26, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(mode.subtitle)
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(BoardRules.bjLongDate(store.now))
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                    Text(BoardRules.bjClockText(store.now, seconds: true))
                        .font(.appSystem(size: 22, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Theme.gold)
                    Text("北京时间 · 真实走时")
                        .font(.appSystem(size: 9))
                        .foregroundStyle(Theme.textMuted)
                }
                if mode != .settings {
                    Button {
                        store.showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.appSystem(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Circle(), tone: .neutral))
                    .accessibilityLabel("设置与关于")
                }
            }

            if showsStationSwitch {
                StationSwitchBar()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .frame(maxWidth: Theme.contentMaxWidth)
        .frame(maxWidth: .infinity)
    }
}

struct StationSwitchBar: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.quickStations) { station in
                    quickButton(station)
                }
                Button {
                    store.showPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass")
                            .font(.appSystem(size: 11, weight: .semibold))
                        Text("全国车站")
                            .font(.appSystem(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))

                if !store.isCurrentStationQuick {
                    Text(store.currentStation.name)
                        .font(.appSystem(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.goldSoft)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .liquidGlass(tone: .selected)
                }
            }
        }
    }

    private func quickButton(_ station: Station) -> some View {
        let active = store.selectedStationID == station.id
        return Button {
            store.selectStation(station.id)
        } label: {
            Text(station.name)
                .font(.appSystem(size: 12, weight: .semibold))
                .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .contentShape(Capsule())
        }
        .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
    }
}
