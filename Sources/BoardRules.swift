import Foundation
import SwiftUI

/// 车次状态（仅按计划时刻与北京时间本地推断，非官方状态）。
struct TrainStatus: Equatable {
    let key: String
    let label: String

    var color: Color {
        switch key {
        case "soon": return Theme.green
        case "waiting": return Theme.blue
        case "arriving", "stopping": return Theme.cyan
        default: return Theme.gray
        }
    }
}

/// 车站大屏与车站信息的纯规则，逐条对照网页端 `board_model.js` / `app.js` 实现。
enum BoardRules {
    static let windowMinutes = 60
    static let checkWindowMinutes = 15
    static let maxRows = 40
    static let pageSize = 14
    static let pageIntervalMs: Double = 20000

    enum Direction: String, Hashable {
        case up
        case down

        var title: String { self == .up ? "上行" : "下行" }
        var spacedTitle: String { self == .up ? "上 行" : "下 行" }
        var english: String { self == .up ? "UP · PLANNED DEPARTURES" : "DOWN · PLANNED DEPARTURES" }
    }

    enum BoardStatus: String, Hashable {
        case ticket
        case waiting
        case later

        var label: String {
            switch self {
            case .ticket: return "检票"
            case .waiting: return "候车"
            case .later: return "后续"
            }
        }

        var color: Color {
            switch self {
            case .ticket: return Theme.green
            case .waiting: return Theme.blue
            case .later: return Theme.gray
            }
        }
    }

    struct BoardRow: Hashable {
        let train: Train
        let direction: Direction
        let effectiveDepartureMinute: Int
        let minutesToDeparture: Double
        let boardStatus: BoardStatus
        let inWindow: Bool

        var rowID: String {
            "\(train.id)|\(train.trainNo)|\(effectiveDepartureMinute)"
        }
    }

    struct BoardModel {
        let up: [BoardRow]
        let down: [BoardRow]
    }

    struct PageState {
        let page: Int
        let pages: Int
        let total: Int
        let pageSize: Int
        let start: Int
        let end: Int
        let secondsToNext: Int?
    }

    // MARK: - 北京时间

    static let bjCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600) ?? TimeZone.current
        calendar.locale = Locale(identifier: "zh_CN")
        return calendar
    }()

    static func bjDateKey(_ date: Date) -> String {
        let parts = bjCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func bjMinuteOfDay(_ date: Date) -> Double {
        let parts = bjCalendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(parts.hour ?? 0) * 60 + Double(parts.minute ?? 0) + Double(parts.second ?? 0) / 60
    }

    static func bjClockText(_ date: Date, seconds: Bool = true) -> String {
        let parts = bjCalendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = String(format: "%02d", parts.hour ?? 0)
        let minute = String(format: "%02d", parts.minute ?? 0)
        if seconds {
            return "\(hour):\(minute):\(String(format: "%02d", parts.second ?? 0))"
        }
        return "\(hour):\(minute)"
    }

    static func bjLongDate(_ date: Date) -> String {
        let parts = bjCalendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let weekdayIndex = max(0, min(6, (parts.weekday ?? 1) - 1))
        return "\(parts.year ?? 0)年\(parts.month ?? 0)月\(parts.day ?? 0)日 \(weekdays[weekdayIndex])"
    }

    /// 把分钟数（可为跨日 1440+）格式化为 HH:mm，自动按 24 小时取模。
    static func minuteLabel(_ minute: Int) -> String {
        let wrapped = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", wrapped / 60, wrapped % 60)
    }

    // MARK: - 01 车站信息：车次状态（本地推断）

    static func trainStatus(_ train: Train, boardDate: String, now: Date) -> TrainStatus {
        if !boardDate.isEmpty && boardDate != bjDateKey(now) {
            return TrainStatus(key: "otherday", label: "—")
        }
        let nowMin = bjMinuteOfDay(now)
        let arrive = train.arriveMinute.map(Double.init)
        let depart = train.departMinute.map(Double.init)

        switch (arrive, depart) {
        case (nil, .some(let dep)):
            if nowMin >= dep { return TrainStatus(key: "departed", label: "已发车") }
            if dep - nowMin <= 20 { return TrainStatus(key: "soon", label: "即将发车") }
            return TrainStatus(key: "waiting", label: "候车")
        case (.some(let arr), nil):
            if nowMin >= arr { return TrainStatus(key: "arrived", label: "已到达") }
            if arr - nowMin <= 15 { return TrainStatus(key: "arriving", label: "即将到达") }
            return TrainStatus(key: "waiting", label: "候车")
        case (.some(let arr), .some(let dep)):
            let depAdjusted = train.departsNextDay ? dep + 1440 : dep
            if nowMin < arr {
                if arr - nowMin <= 15 { return TrainStatus(key: "arriving", label: "即将到达") }
                return TrainStatus(key: "waiting", label: "候车")
            }
            if nowMin < depAdjusted { return TrainStatus(key: "stopping", label: "停站中") }
            return TrainStatus(key: "departed", label: "已发车")
        default:
            return TrainStatus(key: "unknown", label: "—")
        }
    }

    // MARK: - 02 车站大屏：方向 / 有效开点

    /// 上行 = 车次号末位数字为偶数；下行 = 奇数；没有数字则无法推断、不进入两列。
    static func directionFromTrainNo(_ trainNo: String) -> Direction? {
        let digits = trainNo.filter { $0.isASCII && $0.isNumber }
        guard let last = digits.last, let value = last.wholeNumberValue else { return nil }
        return value % 2 == 0 ? .up : .down
    }

    /// 计划开点（0..1439）；只有上游 `departsNextDay` 才会把开点移到次日。
    static func effectiveDepartureMinute(_ train: Train) -> Int? {
        guard let minute = train.departMinute, minute >= 0, minute < 1440 else { return nil }
        return minute + (train.departsNextDay ? 1440 : 0)
    }

    private static func byDepartureThenTrainNo(_ a: BoardRow, _ b: BoardRow) -> Bool {
        if a.effectiveDepartureMinute != b.effectiveDepartureMinute {
            return a.effectiveDepartureMinute < b.effectiveDepartureMinute
        }
        return a.train.trainNo < b.train.trainNo
    }

    /// 未来 1 小时内（含边界）的检票 / 候车车次，每侧最多 40 条。
    static func upcomingModel(_ payload: TrainsResponse, nowMinute: Double, todayDate: String) -> BoardModel {
        guard !todayDate.isEmpty, payload.date == todayDate, nowMinute.isFinite else {
            return BoardModel(up: [], down: [])
        }
        var candidates: [BoardRow] = []
        for train in payload.trains {
            guard let dep = effectiveDepartureMinute(train) else { continue }
            let depValue = Double(dep)
            if depValue < nowMinute || depValue > nowMinute + Double(windowMinutes) { continue }
            guard let direction = directionFromTrainNo(train.trainNo) else { continue }
            let minutes = depValue - nowMinute
            let status: BoardStatus = minutes <= Double(checkWindowMinutes) ? .ticket : .waiting
            candidates.append(
                BoardRow(
                    train: train, direction: direction, effectiveDepartureMinute: dep,
                    minutesToDeparture: minutes, boardStatus: status, inWindow: true
                )
            )
        }
        candidates.sort(by: byDepartureThenTrainNo)
        let up = Array(candidates.filter { $0.direction == .up }.prefix(maxRows))
        let down = Array(candidates.filter { $0.direction == .down }.prefix(maxRows))
        return BoardModel(up: up, down: down)
    }

    /// 窗口优先，余位用 1 小时以后（严格大于 now+60）的当天车次补足到 targetRows（默认 14）。
    /// 补足行标记为「后续」，不推断检票 / 候车。每侧仍受 40 条上限约束。
    static func filledModel(_ payload: TrainsResponse, nowMinute: Double, todayDate: String, targetRows: Int = BoardRules.pageSize) -> BoardModel {
        guard !todayDate.isEmpty, payload.date == todayDate, nowMinute.isFinite else {
            return BoardModel(up: [], down: [])
        }
        let target = min(maxRows, max(0, min(targetRows, maxRows)))
        let windowModel = upcomingModel(payload, nowMinute: nowMinute, todayDate: todayDate)

        var laterUp: [BoardRow] = []
        var laterDown: [BoardRow] = []
        for train in payload.trains {
            guard let dep = effectiveDepartureMinute(train) else { continue }
            let depValue = Double(dep)
            if depValue <= nowMinute + Double(windowMinutes) { continue }
            guard let direction = directionFromTrainNo(train.trainNo) else { continue }
            let row = BoardRow(
                train: train, direction: direction, effectiveDepartureMinute: dep,
                minutesToDeparture: depValue - nowMinute, boardStatus: .later, inWindow: false
            )
            if direction == .up { laterUp.append(row) } else { laterDown.append(row) }
        }
        laterUp.sort(by: byDepartureThenTrainNo)
        laterDown.sort(by: byDepartureThenTrainNo)

        let needUp = max(0, target - windowModel.up.count)
        let needDown = max(0, target - windowModel.down.count)
        let combinedUp = windowModel.up + Array(laterUp.prefix(needUp))
        let combinedDown = windowModel.down + Array(laterDown.prefix(needDown))
        let up = Array(combinedUp.prefix(maxRows))
        let down = Array(combinedDown.prefix(maxRows))
        return BoardModel(up: up, down: down)
    }

    // MARK: - 02 车站大屏：20 秒自动翻页

    static func pageState(totalRows: Int, elapsedMs: Double, pageSize: Int = BoardRules.pageSize) -> PageState {
        let size = max(1, pageSize)
        let total = max(0, totalRows)
        let pages = max(1, Int(ceil(Double(total) / Double(size))))
        let elapsed = max(0, elapsedMs.isFinite ? elapsedMs : 0)
        if pages == 1 {
            return PageState(page: 0, pages: 1, total: total, pageSize: size, start: 0, end: min(total, size), secondsToNext: nil)
        }
        let page = Int(floor(elapsed / pageIntervalMs)) % pages
        let remainder = elapsed.truncatingRemainder(dividingBy: pageIntervalMs)
        let remainingMs = pageIntervalMs - remainder
        let secondsToNext = max(0, Int(ceil(remainingMs / 1000)))
        return PageState(
            page: page, pages: pages, total: total, pageSize: size,
            start: page * size, end: min(total, (page + 1) * size),
            secondsToNext: secondsToNext
        )
    }

    static func pagerText(totalRows: Int, elapsedMs: Double, pageSize: Int = BoardRules.pageSize) -> String {
        let state = pageState(totalRows: totalRows, elapsedMs: elapsedMs, pageSize: pageSize)
        if state.pages == 1 {
            return "第 1/1 页 · 距翻页 — 秒 · 共 \(state.total) 条 · 仅 1 页，不翻页"
        }
        return "第 \(state.page + 1)/\(state.pages) 页 · 距翻页 \(state.secondsToNext ?? 0) 秒 · 共 \(state.total) 条"
    }
}
