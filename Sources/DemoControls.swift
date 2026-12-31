import SwiftUI

/// 用于读取滚动内容可用宽度的 PreferenceKey。
struct DemoWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 03 / 04 的车站切换（仅 北京丰台 / 哈尔滨站，和 01 / 02 的全国车站选择互不联动）。
struct DemoStationSwitch: View {
    let stationID: String
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(DemoData.stations) { station in
                let active = station.id == stationID
                Button {
                    onSelect(station.id)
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
            Spacer(minLength: 0)
        }
    }
}

/// 虚拟时钟控制条：日期 / 时刻、暂停 / 播放、倍速 1× / 10× / 60× / 300×、跳转到时刻。
struct VirtualClockBar: View {
    let clock: VirtualClock
    let nowMs: Double
    let onToggle: () -> Void
    let onSpeed: (Double) -> Void
    let onJump: (Int, Int) -> Void

    @State private var jumpDate: Date = Date()
    private let speeds: [Double] = [1, 10, 60, 300]

    var body: some View {
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DemoClock.dateAndWeekday(nowMs))
                            .font(.appSystem(size: 11, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                        Text(DemoClock.clockText(nowMs, seconds: true))
                            .font(.appSystem(size: 26, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(Theme.gold)
                    }
                    Spacer(minLength: 4)
                    Button(action: onToggle) {
                        Image(systemName: clock.running ? "pause.fill" : "play.fill")
                            .font(.appSystem(size: 14, weight: .bold))
                            .foregroundStyle(Theme.goldSoft)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Circle(), tone: .neutral))
                    .accessibilityLabel(clock.running ? "暂停推演" : "继续推演")

                    Menu {
                        ForEach(speeds, id: \.self) { speed in
                            Button {
                                onSpeed(speed)
                            } label: {
                                Text("\(speedLabel(speed))×")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(speedLabel(clock.speed))×")
                                .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.appSystem(size: 9, weight: .bold))
                        }
                        .foregroundStyle(Theme.goldSoft)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .contentShape(Capsule())
                        .liquidGlass(tone: .neutral)
                    }
                    .accessibilityLabel("推演倍速")
                }

                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(clock.running ? Theme.green : Theme.gray)
                            .frame(width: 7, height: 7)
                        Text(clock.running ? "\(speedLabel(clock.speed))× 推演" : "已暂停")
                            .font(.appSystem(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 4)
                    DatePicker("跳转到时刻", selection: $jumpDate, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .tint(Theme.gold)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                    Button {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: jumpDate)
                        onJump(comps.hour ?? 0, comps.minute ?? 0)
                    } label: {
                        Text("跳转")
                            .font(.appSystem(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .selected))
                }
            }
        }
        .onAppear {
            jumpDate = Date(timeIntervalSince1970: nowMs / 1000)
        }
    }

    private func speedLabel(_ speed: Double) -> String {
        "\(Int(speed.rounded()))"
    }
}

struct DemoSegmentedOption<Value: Hashable>: Identifiable {
    let label: String
    let value: Value
    var id: Value { value }
}

/// 等宽玻璃分段控件（运行图缩放 / 底图模式）。
struct DemoSegmentedControl<Value: Hashable>: View {
    let options: [DemoSegmentedOption<Value>]
    let selected: Value
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options) { option in
                let active = option.value == selected
                Button {
                    onSelect(option.value)
                } label: {
                    Text(option.label)
                        .font(.appSystem(size: 12, weight: .semibold))
                        .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
            }
        }
    }
}

/// 03 / 04 的线路页签（横向可滚动）。
struct DemoRouteTabs: View {
    let routes: [DemoRoute]
    let activeID: String
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(routes) { route in
                    let active = route.id == activeID
                    Button {
                        onSelect(route.id)
                    } label: {
                        Text(route.name)
                            .font(.appSystem(size: 12, weight: .semibold))
                            .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
                }
            }
            .padding(.vertical, 1)
        }
    }
}

/// 推演状态胶囊（候车 / 运行中 / 停站中 / 晚点 +N 分 / 已到达 …）。
struct DemoStatusPill: View {
    let status: DemoStatus

    var body: some View {
        Text(status.label)
            .font(.appSystem(size: 11, weight: .semibold))
            .foregroundStyle(status.color.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(status.color.color.opacity(0.14)))
            .overlay(Capsule().stroke(status.color.color.opacity(0.42), lineWidth: 1))
            .fixedSize()
    }
}

/// 详情卡的一对小字段（标题 + 值）。
struct DemoKV: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
            Text(value)
                .font(.appSystem(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 「模拟晚点 +10 分 / 恢复正点」按钮组（只改动本板块的当前副本）。
struct DemoDelayActions: View {
    let onDelay: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onDelay) {
                Text("模拟晚点 +10 分")
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
            }
            .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))

            Button(action: onClear) {
                Text("恢复正点")
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
            }
            .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
        }
    }
}

/// 04 底部图例：运行中 / 停站中 / 候车 / 晚点。
struct DemoLegend: View {
    var body: some View {
        HStack(spacing: 10) {
            item("运行中", Theme.green)
            item("停站中", Theme.cyan)
            item("候车", Theme.blue)
            item("晚点", Theme.orange)
        }
    }

    private func item(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title)
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

/// 两点线段上最近距离（用于 Canvas 点击命中检测）。
func demoDistanceToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
    let vx = b.x - a.x
    let vy = b.y - a.y
    let wx = p.x - a.x
    let wy = p.y - a.y
    let len2 = vx * vx + vy * vy
    if len2 <= 0.0001 { return hypot(wx, wy) }
    let t = max(0, min(1, (wx * vx + wy * vy) / len2))
    return hypot(p.x - (a.x + vx * t), p.y - (a.y + vy * t))
}
