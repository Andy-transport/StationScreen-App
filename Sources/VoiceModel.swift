import Foundation

/// 01 车站信息「车站语音播报」的本地推算模型，逐条对照网页端 `voice_model.js`。
///
/// 所有时刻仅由 12306 计划到点 / 开点分钟数与北京时间推算，不是官方广播时间或实时状态：
/// - 检票：开点前 20 分
/// - 催促：开点前 10 分
/// - 停止检票：开点前 5 分
/// - 到站：终到按计划到点；过路车（非终到且有计划开点）提前 10 分作到站预告
enum VoiceModel {
    /// 追赶窗口：事件到点后 90 秒内仍可补播（`VOICE_CATCHUP_MS`）。
    static let catchupMs: Double = 90_000

    static let leadCheckinMinutes = 20
    static let leadUrgeMinutes = 10
    static let leadStopMinutes = 5
    static let leadArriveThroughMinutes = 10

    /// 播报场景（对话框顺序与网页端 `voiceScenesForDialog` 一致：检票 / 到站 / 催促 / 停止检票）。
    enum Scene: String, CaseIterable, Identifiable {
        case checkin
        case arrive
        case urge
        case stop

        var id: String { rawValue }

        /// 场景标签（`VOICE_SCENE_LABELS`）。
        var label: String {
            switch self {
            case .checkin: return "检票"
            case .arrive: return "到站"
            case .urge: return "催促"
            case .stop: return "停止检票"
            }
        }

        /// 对话框里的场景说明（`voiceScenesForDialog`）。
        var desc: String {
            switch self {
            case .checkin:
                return "使用素材包“开始检票”模板，拼接始发、终到、车次等录音；开点前 20 分自动播报。"
            case .arrive:
                return "终到用“旅客出站提示”（计划到点），过路车用“过路车进站提示”（到点前 10 分预告）。"
            case .urge:
                return "使用素材包“催检”模板，拼接终到、车次与可用站台录音；开点前 10 分自动播报。"
            case .stop:
                return "复用“开始检票”前缀与新版车次素材，拼接旧版 RailwayBroadcast 的真实停检尾句（“现在停止检票……”）；开点前 5 分自动播报，跨素材包音色 / 音质可能有差异。"
            }
        }
    }

    /// `POST /api/announcements/synthesize` 的 `fields` 字段（与网页端 `fieldsFor` 一致）。
    struct Fields: Codable, Hashable {
        let trainNo: String
        let origin: String
        let dest: String
        let platform: String
        let through: Bool
    }

    struct Event: Identifiable, Hashable {
        let key: String
        let trainId: String
        let trainNo: String
        let scene: Scene
        /// 事件标签：检票 / 到站 / 到站预告 / 催促 / 停止检票。
        let label: String
        let atMs: Double
        let timingLabel: String
        let through: Bool
        let fields: Fields

        var id: String { key }

        var date: Date { Date(timeIntervalSince1970: atMs / 1000) }

        /// 对话框里的推算时刻文案，如 `23:11 · 开点前 20 分`。
        var dialogTimingText: String {
            "\(BoardRules.bjClockText(date, seconds: false)) · \(timingLabel)"
        }
    }

    struct SceneChoice: Identifiable {
        let scene: Scene
        let event: Event?

        var id: String { scene.rawValue }
        var title: String { scene.label }
        var desc: String { scene.desc }

        var timingText: String {
            if let event { return event.dialogTimingText }
            return "该车次无对应计划时刻"
        }
    }

    // MARK: - 北京时间日期起点

    /// 把 `YYYY-MM-DD`（北京时间日期）转成当天 00:00 北京时间对应的毫秒时间戳。
    static func dayStartMs(_ dateKey: String) -> Double? {
        let parts = dateKey.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        guard let date = BoardRules.bjCalendar.date(from: comps) else { return nil }
        return date.timeIntervalSince1970 * 1000
    }

    // MARK: - 事件推算（`voiceEventsForPayload`）

    /// 仅返回 payload.date 等于北京时间当天时的全部推算事件（按时刻 / 车次 / 场景排序）。
    static func events(for payload: TrainsResponse, stationId: String, nowMs: Double) -> [Event] {
        let now = Date(timeIntervalSince1970: nowMs / 1000)
        guard payload.date == BoardRules.bjDateKey(now), let dayStart = dayStartMs(payload.date) else { return [] }
        var result: [Event] = []
        for train in payload.trains {
            result.append(contentsOf: rawEvents(for: train, date: payload.date, dayStartMs: dayStart, stationId: stationId))
        }
        return result.sorted(by: byTimeTrainScene)
    }

    /// 单车次事件（试听对话框用）。
    static func events(forTrain train: Train, boardDate: String, stationId: String, nowMs: Double) -> [Event] {
        let now = Date(timeIntervalSince1970: nowMs / 1000)
        guard boardDate == BoardRules.bjDateKey(now), let dayStart = dayStartMs(boardDate) else { return [] }
        return rawEvents(for: train, date: boardDate, dayStartMs: dayStart, stationId: stationId).sorted(by: byTimeTrainScene)
    }

    private static func fields(for train: Train, through: Bool) -> Fields {
        Fields(
            trainNo: train.trainNo,
            origin: train.origin ?? "",
            dest: train.destination ?? "",
            platform: train.platform ?? "",
            through: through
        )
    }

    private static func rawEvents(for train: Train, date: String, dayStartMs: Double, stationId: String) -> [Event] {
        guard !train.trainNo.isEmpty, train.trainNo != "—" else { return [] }
        let trainId = train.id.isEmpty ? train.trainNo : train.id
        var result: [Event] = []

        func add(_ scene: Scene, _ label: String, _ atMs: Double, _ timingLabel: String, _ through: Bool) {
            guard atMs.isFinite else { return }
            let key = "\(stationId)|\(date)|\(trainId)|\(scene.rawValue)|\(Int64(atMs.rounded()))|\(through ? 1 : 0)"
            result.append(
                Event(
                    key: key,
                    trainId: trainId,
                    trainNo: train.trainNo,
                    scene: scene,
                    label: label,
                    atMs: atMs,
                    timingLabel: timingLabel,
                    through: through,
                    fields: fields(for: train, through: through)
                )
            )
        }

        if let departMinute = train.departMinute {
            let depMs = dayStartMs + (Double(departMinute) + (train.departsNextDay ? 1440 : 0)) * 60_000
            add(.checkin, "检票", depMs - Double(leadCheckinMinutes) * 60_000, "开点前 \(leadCheckinMinutes) 分", false)
            add(.urge, "催促", depMs - Double(leadUrgeMinutes) * 60_000, "开点前 \(leadUrgeMinutes) 分", false)
            add(.stop, "停止检票", depMs - Double(leadStopMinutes) * 60_000, "开点前 \(leadStopMinutes) 分", false)
        }

        if let arriveMinute = train.arriveMinute {
            let arrMs = dayStartMs + Double(arriveMinute) * 60_000
            let through = !train.terminatesAtStation && train.departMinute != nil
            add(
                .arrive,
                through ? "到站预告" : "到站",
                through ? arrMs - Double(leadArriveThroughMinutes) * 60_000 : arrMs,
                through ? "到点前 \(leadArriveThroughMinutes) 分预告" : "计划到点",
                through
            )
        }

        return result
    }

    private static func byTimeTrainScene(_ a: Event, _ b: Event) -> Bool {
        if a.atMs != b.atMs { return a.atMs < b.atMs }
        let byTrain = a.trainNo.localizedStandardCompare(b.trainNo)
        if byTrain != .orderedSame { return byTrain == .orderedAscending }
        return a.scene.rawValue < b.scene.rawValue
    }

    // MARK: - 查询与即将播报

    static func event(for events: [Event], trainId: String, scene: Scene) -> Event? {
        events.first { $0.trainId == trainId && $0.scene == scene }
    }

    /// 试听对话框的 4 个场景（检票 / 到站 / 催促 / 停止检票）。
    static func sceneChoices(for train: Train, events: [Event]) -> [SceneChoice] {
        let trainId = train.id.isEmpty ? train.trainNo : train.id
        return Scene.allCases.map { scene in
            SceneChoice(scene: scene, event: event(for: events, trainId: trainId, scene: scene))
        }
    }

    /// 尚未播报、已到达开启锚点、仍在追赶窗口内的未来事件（`voiceUpcoming`）。
    static func upcoming(events: [Event], announced: Set<String>, armedAtMs: Double, nowMs: Double) -> [Event] {
        events.filter { ev in
            ev.atMs >= armedAtMs
                && ev.atMs + catchupMs >= nowMs
                && !announced.contains(ev.key)
        }
    }
}
