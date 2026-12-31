import SwiftUI

/// 02 车站大屏：上行 / 下行 分列（iPad / 横屏并排，iPhone 竖屏分段切换），
/// 1 小时内检票 / 候车优先，余位用「后续」补足，每页 14 条、20 秒自动翻页。
struct ShowBoardView: View {
    @EnvironmentObject private var store: AppStore
    /// 由背景 GeometryReader 量出的可用宽度，>= 640pt（iPad / 横屏）时上下行并排。
    @State private var contentWidth: CGFloat = 0

    var body: some View {
        let slot = store.currentSlot
        let wide = contentWidth >= 640
        VStack(spacing: 14) {
            BoardHeadCard(wide: wide)
            SourceCard(slot: slot)
            if let payload = slot.payload {
                boardBody(payload: payload, wide: wide)
            } else if slot.loading {
                InfoMessageCard(
                    title: "正在读取当天全部车次…",
                    detail: "随后按北京时间筛选未来 1 小时，并用当天后续车次补足当前页。"
                )
            } else {
                InfoMessageCard(
                    title: "车次数据暂时不可用",
                    detail: slot.error.isEmpty
                        ? "将自动重试，也可点击「立即刷新」。"
                        : "\(slot.error)。将自动重试，也可点击「立即刷新」。",
                    isError: true,
                    retry: { Task { await store.refreshTrains(force: true) } }
                )
            }
            Text("上行 / 下行按车次号末位奇偶推断（偶数为上行、奇数为下行）；检票 / 候车按计划开点本地推断，均非官方状态，仅供参考。每侧最多 40 条、每页 14 条、20 秒翻页。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 112)
        .frame(maxWidth: Theme.contentMaxWidth)
        .frame(maxWidth: .infinity)
        .background(
            GeometryReader { geometry in
                Color.clear.preference(key: TabContentWidthKey.self, value: geometry.size.width)
            }
        )
        .onPreferenceChange(TabContentWidthKey.self) { newWidth in
            contentWidth = newWidth
        }
    }

    @ViewBuilder
    private func boardBody(payload: TrainsResponse, wide: Bool) -> some View {
        if !payload.date.isEmpty && payload.date != BoardRules.bjDateKey(store.now) {
            InfoMessageCard(
                title: "接口返回的不是北京时间当天车次",
                detail: "无法套用“未来 1 小时”口径，请稍后刷新。"
            )
        } else {
            let nowMinute = BoardRules.bjMinuteOfDay(store.now)
            let model = BoardRules.filledModel(payload, nowMinute: nowMinute, todayDate: payload.date)
            let elapsedMs = max(0, store.now.timeIntervalSince(store.pagerAnchor) * 1000)
            if wide {
                HStack(alignment: .top, spacing: 14) {
                    DirectionPanel(side: .up, rows: model.up, elapsedMs: elapsedMs)
                    DirectionPanel(side: .down, rows: model.down, elapsedMs: elapsedMs)
                }
            } else {
                VStack(spacing: 12) {
                    DirectionSwitch()
                    DirectionPanel(
                        side: store.boardSide,
                        rows: store.boardSide == .up ? model.up : model.down,
                        elapsedMs: elapsedMs
                    )
                }
            }
        }
    }
}

struct BoardHeadCard: View {
    @EnvironmentObject private var store: AppStore
    let wide: Bool

    var body: some View {
        let station = store.currentStation
        Panel {
            Group {
                if wide {
                    HStack(alignment: .center, spacing: 16) {
                        stationIdent(station)
                        Spacer(minLength: 8)
                        titleBlock
                        Spacer(minLength: 8)
                        dateClock
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        stationIdent(station)
                        HStack(alignment: .bottom, spacing: 10) {
                            titleBlock
                            Spacer(minLength: 6)
                            dateClock
                        }
                    }
                }
            }
        }
    }

    private func stationIdent(_ station: Station) -> some View {
        HStack(spacing: 10) {
            SealBox(text: String((station.city.isEmpty ? station.name : station.city).prefix(1)))
            VStack(alignment: .leading, spacing: 3) {
                Text(station.full)
                    .font(.appSystem(size: 22, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(station.en) · \(station.code) · \(station.bureau)")
                    .font(.appSystem(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("旅客服务信息")
                .font(.appSystem(size: 16, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("PASSENGER INFORMATION DISPLAY")
                .font(.appSystem(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(Theme.gold)
        }
    }

    private var dateClock: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(BoardRules.bjLongDate(store.now))
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
            Text(BoardRules.bjClockText(store.now))
                .font(.appSystem(size: 22, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(Theme.gold)
            Text("北京时间 · 真实走时 · 车次约 45 秒自动刷新")
                .font(.appSystem(size: 9))
                .foregroundStyle(Theme.textMuted)
        }
    }
}

struct DirectionSwitch: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        HStack(spacing: 8) {
            directionButton(.up, title: "上行", sub: "UP")
            directionButton(.down, title: "下行", sub: "DOWN")
        }
    }

    private func directionButton(_ side: BoardRules.Direction, title: String, sub: String) -> some View {
        let active = store.boardSide == side
        return Button {
            store.boardSide = side
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.appSystem(size: 14, weight: .semibold))
                Text(sub)
                    .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                    .opacity(0.75)
            }
            .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .contentShape(Capsule())
        }
        .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .primary : .neutral))
    }
}

struct DirectionPanel: View {
    let side: BoardRules.Direction
    let rows: [BoardRules.BoardRow]
    let elapsedMs: Double

    var body: some View {
        let paging = BoardRules.pageState(totalRows: rows.count, elapsedMs: elapsedMs)
        let slice = Array(rows[paging.start..<min(paging.end, rows.count)])
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(side.spacedTitle)
                            .font(.appSystem(size: 19, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(side.english)
                            .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(1.0)
                            .foregroundStyle(Theme.gold)
                    }
                    Spacer(minLength: 4)
                    Text(String(format: "%02d 列", rows.count))
                        .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                }

                HStack(spacing: 8) {
                    Text("计划开点").frame(width: 54, alignment: .leading)
                    Text("车次 / 类型 / 始发 → 终到").frame(maxWidth: .infinity, alignment: .leading)
                    Text("站台").frame(width: 42, alignment: .center)
                    Text("状态").frame(width: 48, alignment: .trailing)
                }
                .font(.appSystem(size: 10, weight: .medium))
                .foregroundStyle(Theme.textMuted)

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                if slice.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("未来 1 小时内暂无\(side.title)检票或候车车次")
                            .font(.appSystem(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("当天也没有可补充的\(side.title)后续车次；严格按计划开点筛选，不是当天全部车次。")
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 0) {
                        ForEach(slice.indices, id: \.self) { index in
                            BoardRowView(row: slice[index])
                            if index < slice.count - 1 {
                                Rectangle()
                                    .fill(Theme.border.opacity(0.55))
                                    .frame(height: 1)
                            }
                        }
                    }
                }

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                Text(BoardRules.pagerText(totalRows: rows.count, elapsedMs: elapsedMs))
                    .font(.appSystem(size: 11, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(rows.count > BoardRules.pageSize ? Theme.gold : Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

struct BoardRowView: View {
    let row: BoardRules.BoardRow

    var body: some View {
        HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(BoardRules.minuteLabel(row.effectiveDepartureMinute))
                    .font(.appSystem(size: 15, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gold)
                if row.train.departsNextDay {
                    Text("次日")
                        .font(.appSystem(size: 8, weight: .semibold))
                        .foregroundStyle(Theme.gold)
                }
            }
            .frame(width: 54, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(row.train.trainNo)
                        .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                    Text(row.train.type.isEmpty ? "—" : row.train.type)
                        .font(.appSystem(size: 10))
                        .foregroundStyle(Theme.goldSoft)
                }
                Text("\(originText) → \(destinationText)")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(platformText)
                .font(.appSystem(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 42, alignment: .center)

            BoardStatusPill(status: row.boardStatus)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.vertical, 7)
    }

    private var originText: String {
        let value = row.train.origin ?? ""
        return value.isEmpty ? "—" : value
    }

    private var destinationText: String {
        let value = row.train.destination ?? ""
        return value.isEmpty ? "—" : value
    }

    private var platformText: String {
        let value = row.train.platform ?? ""
        return value.isEmpty ? "—" : value
    }
}

/// 量取当前标签页内容宽度，用于切换大屏的并排 / 分段布局。
private struct TabContentWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
