import SwiftUI

/// 01 车站信息：实时车次列表 + 搜索 + 筛选。
struct StationInfoView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var voice: VoiceService
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var voiceTarget: VoiceTrialTarget?

    var body: some View {
        let slot = store.currentSlot
        let wide = sizeClass == .regular
        VStack(alignment: .leading, spacing: 14) {
                StationVoiceCard()
                SourceCard(slot: slot)
                StationIdentityCard()

                if let payload = slot.payload {
                    let rows = store.filteredTrains(for: payload)
                    StatsStrip(payload: payload, shownCount: rows.count)
                    InfoFilterBar()
                    if rows.isEmpty {
                        emptyCard(payload: payload)
                    } else {
                        TrainRowsSection(rows: rows, boardDate: payload.date, wide: wide) { train in
                            voiceTarget = VoiceTrialTarget(
                                id: train.id.isEmpty ? train.trainNo : train.id,
                                train: train,
                                boardDate: payload.date,
                                stationId: store.selectedStationID
                            )
                        }
                    }
                } else if slot.loading {
                    InfoMessageCard(
                        title: "正在读取 12306 车站大屏的当天全部车次…",
                        detail: "首次加载通常需要几秒钟，请稍候。"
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

                Text("车次来自 12306 微信小程序「车站大屏」接口的非官方代理；状态仅按计划时刻与北京时间本地推断，不代表官方检票、正晚点或实时运行状态；接口缺失字段显示「—」。")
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
        .sheet(item: $voiceTarget) { target in
            VoiceTrialSheet(target: target)
                .environmentObject(store)
                .environmentObject(voice)
                .presentationBackground { AppBackground() }
        }
    }

    private func emptyCard(payload: TrainsResponse) -> some View {
        let total = payload.counts?.total ?? payload.trains.count
        return InfoMessageCard(
            title: total > 0 ? "没有符合当前筛选条件的车次。" : "接口当天返回 0 趟车次。",
            detail: total > 0 ? "试试清空搜索词，或切回「全部」。" : "请稍后刷新，或切换其他车站查看。"
        )
    }
}

struct StationIdentityCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let station = store.currentStation
        Panel {
            HStack(alignment: .center, spacing: 12) {
                SealBox(text: String((station.city.isEmpty ? station.name : station.city).prefix(1)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(station.full)
                        .font(.appSystem(size: 21, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(station.en) · \(station.code) · \(station.bureau)")
                        .font(.appSystem(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(BoardRules.bjLongDate(store.now))
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                    Text(station.id)
                        .font(.appSystem(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
    }
}

struct StatsStrip: View {
    @EnvironmentObject private var store: AppStore
    let payload: TrainsResponse
    let shownCount: Int

    var body: some View {
        let counts = store.resolvedCounts(for: payload)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                stat("全部", counts.total, strong: true)
                stat("始发", counts.originating)
                stat("终到", counts.terminating)
                stat("经停", counts.through)
                stat("有站台", counts.withPlatform)
                stat("缺站台", counts.missingPlatform, muted: true)
                stat("筛选后显示", shownCount, muted: true)
            }
        }
    }

    private func stat(_ title: String, _ value: Int, strong: Bool = false, muted: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(title)
                .font(.appSystem(size: 11))
                .foregroundStyle(muted ? Theme.textMuted : Theme.textSecondary)
            Text(String(value))
                .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(strong ? Theme.gold : Theme.textPrimary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.panel)
                .shadow(color: Theme.shadow, radius: 4, x: 0, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(strong ? Theme.borderStrong : Theme.border, lineWidth: 1)
        )
    }
}

struct InfoFilterBar: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.appSystem(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textMuted)
                TextField("搜索车次 / 始发 / 终到 / 类型 / 站台", text: $store.infoQuery)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.textPrimary)
                    .font(.appSystem(size: 14))
                if !store.infoQuery.isEmpty {
                    Button {
                        store.infoQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.appSystem(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .frame(width: 26, height: 26)
                            .contentShape(Circle())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Circle(), tone: .neutral))
                    .accessibilityLabel("清空搜索")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 13, style: .continuous), tone: .neutral)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AppStore.Scope.allCases) { scope in
                        FilterChip(title: scope.title, selected: store.infoScope == scope) {
                            store.infoScope = scope
                        }
                    }
                    FilterChip(
                        title: "隐藏已发 / 已到",
                        selected: store.infoHidePast,
                        icon: store.infoHidePast ? "checkmark.circle.fill" : "circle"
                    ) {
                        store.infoHidePast.toggle()
                    }
                }
            }
        }
    }
}

struct TrainRowsSection: View {
    let rows: [Train]
    let boardDate: String
    let wide: Bool
    let onSelect: (Train) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if wide {
                TrainColumnHeader()
            }
            LazyVStack(spacing: 8) {
                ForEach(rows.indices, id: \.self) { index in
                    TrainRowView(train: rows[index], boardDate: boardDate, wide: wide)
                        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                        .onTapGesture { onSelect(rows[index]) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("点击打开播报试听")
                }
            }
        }
    }
}

struct TrainColumnHeader: View {
    var body: some View {
        HStack(spacing: 10) {
            Text("车次").frame(width: 78, alignment: .leading)
            Text("类型").frame(width: 56, alignment: .leading)
            Text("始发 → 终到").frame(maxWidth: .infinity, alignment: .leading)
            Text("到点").frame(width: 54, alignment: .trailing)
            Text("开点").frame(width: 66, alignment: .trailing)
            Text("站台").frame(width: 48, alignment: .center)
            Text("检票口").frame(width: 50, alignment: .center)
            Text("状态").frame(width: 82, alignment: .trailing)
        }
        .font(.appSystem(size: 11, weight: .medium))
        .foregroundStyle(Theme.textMuted)
        .padding(.horizontal, 10)
    }
}

/// 单条车次：宽屏为表格列，窄屏（iPhone 竖屏）为三行卡片。
struct TrainRowView: View {
    let train: Train
    let boardDate: String
    let wide: Bool
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let status = BoardRules.trainStatus(train, boardDate: boardDate, now: store.now)
        Group {
            if wide {
                wideLayout(status: status)
            } else {
                compactLayout(status: status)
            }
        }
    }

    // MARK: 宽屏表格行

    private func wideLayout(status: TrainStatus) -> some View {
        Panel(padding: 10) {
            HStack(spacing: 10) {
                Text(train.trainNo)
                    .font(.appSystem(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.gold)
                    .lineLimit(1)
                    .frame(width: 78, alignment: .leading)

                TypeBadge(text: train.type)
                    .frame(width: 56, alignment: .leading)

                HStack(spacing: 5) {
                    Text(originText)
                    Image(systemName: "arrow.right")
                        .font(.appSystem(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textMuted)
                    Text(destinationText)
                    ScopeTag(train: train)
                }
                .font(.appSystem(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(timeText(train.arrive))
                    .font(.appSystem(size: 13, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 54, alignment: .trailing)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(timeText(train.depart))
                        .font(.appSystem(size: 13, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    if train.departsNextDay {
                        Text("次日")
                            .font(.appSystem(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.gold)
                    }
                }
                .frame(width: 66, alignment: .trailing)

                Text(platformText)
                    .font(.appSystem(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 48, alignment: .center)

                Text("—")
                    .font(.appSystem(size: 13, design: .monospaced))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 50, alignment: .center)

                StatusPill(status: status)
                    .frame(width: 82, alignment: .trailing)
            }
        }
    }

    // MARK: 窄屏卡片行

    private func compactLayout(status: TrainStatus) -> some View {
        Panel(padding: 11) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(train.trainNo)
                        .font(.appSystem(size: 16, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                    TypeBadge(text: train.type)
                    ScopeTag(train: train)
                    Spacer(minLength: 4)
                    StatusPill(status: status)
                }

                HStack(spacing: 5) {
                    Text(originText)
                    Image(systemName: "arrow.right")
                        .font(.appSystem(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textMuted)
                    Text(destinationText)
                }
                .font(.appSystem(size: 14, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        timeFields
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 12) {
                            LabeledTime(title: "到", value: timeText(train.arrive))
                            LabeledTime(title: "开", value: timeText(train.depart), nextDay: train.departsNextDay)
                        }
                        HStack(spacing: 12) {
                            LabeledTime(title: "站台", value: platformText)
                            LabeledTime(title: "检票口", value: "—")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var timeFields: some View {
        LabeledTime(title: "到", value: timeText(train.arrive))
        LabeledTime(title: "开", value: timeText(train.depart), nextDay: train.departsNextDay)
        LabeledTime(title: "站台", value: platformText)
        LabeledTime(title: "检票口", value: "—")
    }

    private var originText: String {
        let value = train.origin ?? ""
        return value.isEmpty ? "—" : value
    }

    private var destinationText: String {
        let value = train.destination ?? ""
        return value.isEmpty ? "—" : value
    }

    private var platformText: String {
        let value = train.platform ?? ""
        return value.isEmpty ? "—" : value
    }

    private func timeText(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "—" }
        return value
    }
}
