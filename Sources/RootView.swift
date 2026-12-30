import SwiftUI
import Combine

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var voice: VoiceService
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
            TabView(selection: tabSelection) {
                TabScaffold { StationInfoView() }
                    .tabItem {
                        Label(AppStore.Mode.info.tabTitle, systemImage: AppStore.Mode.info.tabIcon)
                    }
                    .tag(AppStore.Mode.info)

                TabScaffold { ShowBoardView() }
                    .tabItem {
                        Label(AppStore.Mode.board.tabTitle, systemImage: AppStore.Mode.board.tabIcon)
                    }
                    .tag(AppStore.Mode.board)

                TabScaffold(showsStationSwitch: false) { TimetableView() }
                    .tabItem {
                        Label(AppStore.Mode.timetable.tabTitle, systemImage: AppStore.Mode.timetable.tabIcon)
                    }
                    .tag(AppStore.Mode.timetable)

                TabScaffold(showsStationSwitch: false) { PositionView() }
                    .tabItem {
                        Label(AppStore.Mode.position.tabTitle, systemImage: AppStore.Mode.position.tabIcon)
                    }
                    .tag(AppStore.Mode.position)
            }
            .tint(Theme.gold)
            .onReceive(ticker) { date in
                store.tick(date)
                if store.mode == .info {
                    voice.tick(now: date, payload: store.currentSlot.payload, stationId: store.selectedStationID)
                }
            }
            .onAppear {
                store.start()
                startSplashIfNeeded()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.tick(Date())
                    Task { await store.refreshTrains(force: false) }
                }
            }
            .sheet(isPresented: $store.showPicker) {
                StationPickerView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $store.showSettings) {
                SettingsView()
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

    /// 冷启动时播放一次「550W 站务推演」片头（可在 设置 → 启动动画 关闭）。
    private func startSplashIfNeeded() {
        guard !didStartSplash else { return }
        didStartSplash = true
        if showSplashEnabled {
            splashActive = true
        }
    }
}

/// 底栏标签页共用的滚动骨架：顶部栏（标题 + 实时北京时间 + 设置 + 车站快捷切换）随内容一起滚动，
/// 内容可滚到悬浮底栏下方，各页底部留有充足留白。
/// 03 运行时刻 / 04 列车位置使用各自独立的 北京丰台 / 哈尔滨站 切换（showsStationSwitch = false），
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

/// 顶部栏：编号标题 + 实时北京时间 + 设置按钮 + 车站快捷切换（页面切换已改为原生底部标签栏）。
struct AppTopBar: View {
    @EnvironmentObject private var store: AppStore
    var showsStationSwitch: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.mode.eyebrow)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(Theme.gold)
                    Text(store.mode.title)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(store.mode.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(BoardRules.bjLongDate(store.now))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                    Text(BoardRules.bjClockText(store.now, seconds: true))
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Theme.gold)
                    Text("北京时间 · 真实走时")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.textMuted)
                }
                Button {
                    store.showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.goldSoft)
                        .frame(width: 38, height: 38)
                        .contentShape(Circle())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Circle(), tone: .neutral))
                .accessibilityLabel("设置与关于")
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
                            .font(.system(size: 11, weight: .semibold))
                        Text("全国车站")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))

                if !store.isCurrentStationQuick {
                    Text(store.currentStation.name)
                        .font(.system(size: 12, weight: .semibold))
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
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .contentShape(Capsule())
        }
        .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
    }
}
