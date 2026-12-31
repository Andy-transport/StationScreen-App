import SwiftUI

/// 点车次打开试听 Sheet 时携带的目标车次。
struct VoiceTrialTarget: Identifiable {
    let id: String
    let train: Train
    let boardDate: String
    let stationId: String
}

/// 01 车站信息顶部：`STATION VOICE / 车站语音播报` 卡片。
/// 自动播报开关、当前状态、下一次播报时刻与车次、「停止播报」、「点车次试听」提示。
struct StationVoiceCard: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var voice: VoiceService

    var body: some View {
        let payload = store.currentSlot.payload
        let status = voice.statusText(payload: payload)
        let next = voice.nextText(payload: payload, stationId: store.selectedStationID, now: store.now)
        let on = voice.enabled
        let dotColor: Color = voice.failed ? Theme.red : ((on ? Theme.green : Theme.textMuted))

        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("STATION VOICE")
                            .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(1.5)
                            .foregroundStyle(Theme.gold)
                        HStack(spacing: 7) {
                            Text("车站语音播报")
                                .font(.appSystem(size: 17, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            MicroBadge(text: "本地推算 · 非官方", color: Theme.gold)
                        }
                    }
                    Spacer(minLength: 6)
                    Button {
                        voice.setEnabled(!on)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: on ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                .font(.appSystem(size: 11, weight: .semibold))
                            Text("自动播报：\(on ? "开" : "关")")
                                .font(.appSystem(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(on ? Theme.goldSoft : Theme.textSecondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: on ? .selected : .neutral))
                    .accessibilityLabel("自动播报开关")
                    .accessibilityValue(on ? "开" : "关")
                }

                HStack(alignment: .top, spacing: 7) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 7, height: 7)
                        .padding(.top, 5)
                    Text(status)
                        .font(.appSystem(size: 12, weight: .medium))
                        .foregroundStyle(voice.failed ? Theme.red : Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(next)
                    .font(.appSystem(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Theme.goldSoft)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Text("点车次试听")
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textMuted)
                    Spacer(minLength: 4)
                    Button {
                        voice.stop()
                    } label: {
                        Text("停止播报")
                            .font(.appSystem(size: 12, weight: .semibold))
                            .foregroundStyle(voice.busy ? Theme.goldSoft : Theme.textMuted)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                    .disabled(!voice.busy)
                    .accessibilityLabel("停止播报")
                }

                Text("检票 开点前 20 分 · 催促 10 分 · 停止检票 5 分 · 到站：终到按到点，过路车提前 10 分预告。音频由云端接口合成（需联网），非官方播音。")
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// `{车次} 次播报试听` Sheet：4 个场景（检票 / 到站 / 催促 / 停止检票）+ 推算时刻 + 说明 + 试听。
struct VoiceTrialSheet: View {
    let target: VoiceTrialTarget
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var voice: VoiceService
    @Environment(\.dismiss) private var dismiss

    private let sourceNote = "音频由云端接口拼接用户旧版素材：主体为易程新版预录片段；停止检票尾句使用旧版 RailwayBroadcast「停止检票广播/4.mp3」的真实录音（不 TTS、不克隆、不拼接单字）。每条播报前后自动加“开始 / 结束”提醒音；非铁路官方播音。素材缺站名 / 车型录音时，对应内容不可合成。跨素材包音色 / 音质可能有差异；“停止播报”只控制当前播放。"

    var body: some View {
        let train = target.train
        let nowMs = store.now.timeIntervalSince1970 * 1000
        let events = VoiceModel.events(
            forTrain: train, boardDate: target.boardDate, stationId: target.stationId, nowMs: nowMs
        )
        let choices = VoiceModel.sceneChoices(for: train, events: events)
        let payload = store.currentSlot.payload
        let status = voice.statusText(payload: payload)

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("STATION ANNOUNCEMENT · 试听")
                        .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.5)
                        .foregroundStyle(Theme.gold)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(train.trainNo)
                            .font(.appSystem(size: 23, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.gold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("次播报试听")
                            .font(.appSystem(size: 19, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Text(subtitle(train))
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("以下为本地按计划时刻推算的播报内容与试听，非官方调度，也不代表实际检票或正晚点。试听不受自动播报开关限制。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 8) {
                    ForEach(choices) { choice in
                        choiceRow(choice)
                    }
                }

                Panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(status)
                            .font(.appSystem(size: 12, weight: .medium))
                            .foregroundStyle(voice.failed ? Theme.red : Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button {
                                voice.stop()
                            } label: {
                                Text("停止播报")
                                    .font(.appSystem(size: 12, weight: .semibold))
                                    .foregroundStyle(voice.busy ? Theme.goldSoft : Theme.textMuted)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                            .disabled(!voice.busy)
                            .accessibilityLabel("停止播报")

                            Spacer(minLength: 4)

                            Button {
                                dismiss()
                            } label: {
                                Text("关闭")
                                    .font(.appSystem(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.goldSoft)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .selected))
                            .accessibilityLabel("关闭")
                        }
                    }
                }

                Text(sourceNote)
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
            }
            .padding(16)
            .frame(maxWidth: 660)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func choiceRow(_ choice: VoiceModel.SceneChoice) -> some View {
        let enabled = choice.event != nil
        return Panel(padding: 11) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(choice.title)
                            .font(.appSystem(size: 15, weight: .semibold))
                            .foregroundStyle(enabled ? Theme.textPrimary : Theme.textMuted)
                        Text(choice.timingText)
                            .font(.appSystem(size: 11, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(enabled ? Theme.goldSoft : Theme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(choice.desc)
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button {
                    if let event = choice.event {
                        voice.play(event, source: "preview")
                    }
                } label: {
                    Text("试听")
                        .font(.appSystem(size: 12, weight: .semibold))
                        .foregroundStyle(enabled ? Theme.goldSoft : Theme.textMuted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: enabled ? .primary : .neutral))
                .disabled(!enabled)
                .accessibilityLabel("试听\(choice.title)")
            }
        }
    }

    private func subtitle(_ train: Train) -> String {
        let origin = (train.origin ?? "").isEmpty ? "—" : (train.origin ?? "")
        let destination = (train.destination ?? "").isEmpty ? "—" : (train.destination ?? "")
        let arrive = (train.arrive ?? "").isEmpty ? "—" : (train.arrive ?? "")
        let depart = (train.depart ?? "").isEmpty ? "—" : (train.depart ?? "")
        let platform = (train.platform ?? "").isEmpty ? "—" : (train.platform ?? "")
        return "\(origin) → \(destination) · 到 \(arrive) / 开 \(depart) · 站台 \(platform)"
    }
}
