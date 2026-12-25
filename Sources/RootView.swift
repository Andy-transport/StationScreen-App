import SwiftUI
import Combine

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                AppTopBar()
                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)
                Group {
                    switch store.mode {
                    case .info:
                        StationInfoView()
                    case .board:
                        ShowBoardView()
                    }
                }
            }
        }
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

/// 顶部栏：编号标题 + 实时北京时间 + 设置、01/02 切换、车站快捷切换。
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
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.gold)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.panel))
                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("设置与关于")
            }

            ModeSwitch()
            StationSwitchBar()
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .frame(maxWidth: Theme.contentMaxWidth)
        .frame(maxWidth: .infinity)
    }
}

struct ModeSwitch: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        HStack(spacing: 6) {
            switchButton(.info, title: "01 车站信息", icon: "list.bullet.rectangle")
            switchButton(.board, title: "02 车站大屏", icon: "rectangle.split.2x1")
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private func switchButton(_ mode: AppStore.Mode, title: String, icon: String) -> some View {
        let active = store.mode == mode
        return Button {
            store.setMode(mode)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(active ? Theme.background : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(active ? Theme.gold : Color.clear)
            )
        }
        .buttonStyle(.plain)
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
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.panel))
                    .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)

                if !store.isCurrentStationQuick {
                    Text(store.currentStation.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.gold.opacity(0.14)))
                        .overlay(Capsule().stroke(Theme.borderStrong, lineWidth: 1))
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
                .foregroundStyle(active ? Theme.gold : Theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? Theme.gold.opacity(0.16) : Theme.panel))
                .overlay(Capsule().stroke(active ? Theme.borderStrong : Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
