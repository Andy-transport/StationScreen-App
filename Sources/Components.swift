import SwiftUI

/// 站名首字印章（金边方框）。
struct SealBox: View {
    let text: String
    var size: CGFloat = 44

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(Theme.gold)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .fill(Theme.gold.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .stroke(Theme.borderStrong, lineWidth: 1.2)
            )
    }
}

/// 小号胶囊标签。
struct MicroBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
            .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 1))
            .fixedSize()
    }
}

/// 01 车站信息的状态徽标（已发车 / 即将发车 / 候车 / 即将到达 / 停站中 / 已到达 / —）。
struct StatusPill: View {
    let status: TrainStatus

    var body: some View {
        Text(status.label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(status.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(status.color.opacity(0.14)))
            .overlay(Capsule().stroke(status.color.opacity(0.42), lineWidth: 1))
            .fixedSize()
    }
}

/// 02 车站大屏的状态徽标（检票 / 候车 / 后续）。
struct BoardStatusPill: View {
    let status: BoardRules.BoardStatus

    var body: some View {
        Text(status.label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(status.color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(status.color.opacity(0.14)))
            .overlay(Capsule().stroke(status.color.opacity(0.42), lineWidth: 1))
            .fixedSize()
    }
}

/// 列车类型小徽标（快速 / 动车 / 高速 …）。
struct TypeBadge: View {
    let text: String

    var body: some View {
        Text(text.isEmpty ? "—" : text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.goldSoft)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Theme.gold.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Theme.gold.opacity(0.30), lineWidth: 1)
            )
            .fixedSize()
    }
}

/// 始发 / 终到 / 经停 小标签。
struct ScopeTag: View {
    let train: Train

    private var style: (label: String, color: Color) {
        if train.originAtStation { return ("始发", Theme.gold) }
        if train.terminatesAtStation { return ("终到", Theme.blue) }
        return ("经停", Theme.gray)
    }

    var body: some View {
        Text(style.label)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(style.color)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(style.color.opacity(0.45), lineWidth: 1)
            )
            .fixedSize()
    }
}

/// 筛选 / 开关胶囊按钮。
struct FilterChip: View {
    let title: String
    let selected: Bool
    var icon: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(selected ? Theme.gold : Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(selected ? Theme.gold.opacity(0.16) : Theme.panel))
            .overlay(Capsule().stroke(selected ? Theme.borderStrong : Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// 「到 03:10 / 开 03:38 次日 / 站台 5 / 检票口 —」小字段。
struct LabeledTime: View {
    let title: String
    let value: String
    var nextDay: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(Theme.textMuted)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            if nextDay {
                Text("次日")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.gold)
            }
        }
        .fixedSize()
    }
}

/// 加载 / 空 / 错误提示卡片。
struct InfoMessageCard: View {
    let title: String
    let detail: String
    var isError: Bool = false
    var retry: (() -> Void)? = nil

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: isError ? "exclamationmark.triangle" : "hourglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isError ? Theme.red : Theme.gold)
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isError ? Theme.red : Theme.textPrimary)
                }
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let retry {
                    Button {
                        retry()
                    } label: {
                        Text("重新加载")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().stroke(Theme.borderStrong, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// 数据来源卡片（01 / 02 共用）。
struct SourceCard: View {
    @EnvironmentObject private var store: AppStore
    let slot: AppStore.StationSlot

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 9) {
                if let payload = slot.payload {
                    loadedContent(payload)
                } else if slot.loading {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(Theme.gold)
                        Text("正在读取 12306 车站大屏的当天全部车次…")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                    }
                } else if !slot.error.isEmpty {
                    HStack(spacing: 8) {
                        Text("数据来源")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Theme.borderStrong, lineWidth: 1)
                            )
                        Text("12306 车站大屏（微信小程序接口）")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                    }
                    Text("车次数据暂时不可用：\(slot.error)。将自动重试，也可点击「立即刷新」。")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.red)
                        .fixedSize(horizontal: false, vertical: true)
                    refreshRow
                } else {
                    HStack(spacing: 8) {
                        Text("数据来源")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Theme.borderStrong, lineWidth: 1)
                            )
                        Text("12306 车站大屏（微信小程序接口）")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: 4)
                    }
                    Text("等待加载…")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private func loadedContent(_ payload: TrainsResponse) -> some View {
        HStack(spacing: 8) {
            Text("数据来源")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.gold)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Theme.borderStrong, lineWidth: 1)
                )
            Text(payload.source?.name ?? "12306 车站大屏（微信小程序接口）")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if payload.stale {
                MicroBadge(text: "回退旧缓存", color: Theme.gold)
            } else {
                MicroBadge(text: "已连接上游", color: Theme.green)
            }
        }

        Text("非官方授权 · 非官方实时数据")
            .font(.system(size: 11))
            .foregroundStyle(Theme.textSecondary)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 14) {
                metaItem("车次日期", payload.date.isEmpty ? "—" : payload.date)
                metaItem("抓取于", "\(store.fetchedClockText(for: payload))（\(store.ageText(for: payload))）")
            }
            HStack(alignment: .top, spacing: 14) {
                metaItem("接口数据时间", payload.upstreamBaseDatetime ?? "—")
                metaItem("缓存", payload.stale ? "已过期，展示上次结果" : "有效（TTL \(payload.cacheTtlSeconds ?? 45) 秒）")
            }
        }

        refreshRow

        if let warning = warningText(payload) {
            Text(warning)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var refreshRow: some View {
        HStack(spacing: 10) {
            Text("下次刷新 \(store.nextRefreshText(for: slot)) · 约 45 秒自动刷新")
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 4)
            Button {
                Task { await store.refreshTrains(force: true) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                    Text("立即刷新")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Theme.gold)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.gold.opacity(0.10)))
                .overlay(Capsule().stroke(Theme.borderStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func metaItem(_ title: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(Theme.textMuted)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func warningText(_ payload: TrainsResponse) -> String? {
        if payload.stale {
            let reason = (payload.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return "上游刷新失败：\(reason.isEmpty ? "上游暂不可用" : reason)"
        }
        if !slot.error.isEmpty {
            return "本次刷新失败：\(slot.error)"
        }
        return nil
    }
}
