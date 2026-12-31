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
    /// 已打开过的板块：首次点选时才挂载（保持原有懒加载），之后常驻保留滚动与状态。
    @State private var visited: Set<AppStore.Mode> = [.info]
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
            ZStack(alignment: .bottom) {
                ZStack {
                    ForEach(AppStore.Mode.allCases) { mode in
                        if visited.contains(mode) || store.mode == mode {
                            pageView(mode)
                                .opacity(store.mode == mode ? 1 : 0)
                                .allowsHitTesting(store.mode == mode)
                                .accessibilityHidden(store.mode != mode)
                        }
                    }
                }
                AppBottomBar(selection: tabSelection)
            }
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
                visited.insert(newMode)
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

// MARK: - 6 格紧凑液态玻璃底栏（信息 / 大屏 / 时刻 / 位置 / 预警 / 设置）
// 绝不让「设置」被原生 TabView 折叠进「更多」：使用克制的原生风格自定义底栏，
// 支持自动深浅模式与液态玻璃材质（复用 LiquidGlass.swift 的 `.liquidGlass(in:)`，不触碰 GlassEffectContainer）。

struct AppBottomBar: View {
    @Binding var selection: AppStore.Mode

    private let modes = AppStore.Mode.allCases

    var body: some View {
        HStack(spacing: 0) {
            ForEach(modes) { mode in
                item(mode)
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 5)
        .frame(maxWidth: 560)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), tone: .neutral)
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
    }

    private func item(_ mode: AppStore.Mode) -> some View {
        let active = selection == mode
        return Button {
            selection = mode
        } label: {
            VStack(spacing: 3) {
                Image(systemName: mode.tabIcon)
                    .font(.appSystem(size: 16, weight: .semibold))
                    .frame(height: 19)
                Text(mode.tabTitle)
                    .font(.appSystem(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(active ? Theme.goldSoft : Theme.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(active ? Theme.gold.opacity(0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(active ? Theme.gold.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title) · \(mode.tabTitle)")
        .accessibilityAddTraits(active ? [.isSelected, .isButton] : [.isButton])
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
/// 内容可滚到悬浮底栏下方，各页底部留有充足留白。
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

/// 顶部栏：编号标题 + 实时北京时间 + 设置按钮（点击直达底栏「设置」） + 车站快捷切换。
struct AppTopBar: View {
    @EnvironmentObject private var store: AppStore
    var showsStationSwitch: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.mode.eyebrow)
                        .font(.appSystem(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(Theme.gold)
                    Text(store.mode.title)
                        .font(.appSystem(size: 26, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(store.mode.subtitle)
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
                if store.mode != .settings {
                    Button {
                        store.setMode(.settings)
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
