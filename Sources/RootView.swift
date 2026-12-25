import SwiftUI
import Combine

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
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
        }
        .tint(Theme.gold)
        .onReceive(ticker) { date in
            store.tick(date)
        }
        .onAppear {
            store.start()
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
    }
}

/// 底栏标签页共用的滚动骨架：顶部栏（标题 + 实时北京时间 + 设置 + 车站快捷切换）随内容一起滚动，
/// 内容可滚到悬浮底栏下方，各页底部留有充足留白。
struct TabScaffold<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    AppTopBar()
                    Rectangle()
                        .fill(Theme.border)
                        .frame(height: 1)
                    content()
                }
            }
            .refreshable {
                await store.refreshTrains(force: true)
            }
        }
    }
}

/// 顶部栏：编号标题 + 实时北京时间 + 设置按钮 + 车站快捷切换（页面切换已改为原生底部标签栏）。
struct AppTopBar: View {
    @EnvironmentObject private var store: AppStore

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

            StationSwitchBar()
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
