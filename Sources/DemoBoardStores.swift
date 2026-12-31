import Foundation
import SwiftUI

// MARK: - 03 运行时刻 / 04 列车位置 的独立板块状态
// 网页端四个板块各自独立 localStorage 存档：railops.v3.screen / board / timetable / position。
// 这里同样为 03 / 04 各建一份独立存档（UserDefaults JSON）与独立虚拟时钟，互不联动，
// 也不与 01 / 02 的全国车站选择联动。

private struct TimetableSaved: Codable {
    var station: String
    var routeId: String
    var selected: String?
    var zoom: Double
    var delays: [String: Int]
    var clock: VirtualClock
}

private struct PositionSaved: Codable {
    var station: String
    var routeId: String
    var selected: String?
    var delays: [String: Int]
    var mapMode: String
    var clock: VirtualClock
}

private enum DemoStorage {
    static let timetableKey = "stationscreen.board.timetable"
    static let positionKey = "stationscreen.board.position"
}

@MainActor
final class TimetableStore: ObservableObject {
    @Published var stationID: String
    @Published var routeID: String
    @Published var selectedID: String?
    @Published var zoom: Double
    @Published var delays: [String: Int]
    @Published var clock: VirtualClock
    /// 真实时钟（每 0.25 秒由界面定时器推进），用于换算虚拟时刻。
    @Published var now: Date = Date()
    /// 需要把运行图横向滚到当前时刻时自增。
    @Published var scrollNonce: Int = 0

    init() {
        let fallback = TimetableSaved(
            station: "fengtai",
            routeId: "fg_highspeed",
            selected: "D967",
            zoom: 1,
            delays: [:],
            clock: DemoClock.newClock()
        )
        var saved = fallback
        if let data = UserDefaults.standard.data(forKey: DemoStorage.timetableKey),
           let decoded = try? JSONDecoder().decode(TimetableSaved.self, from: data) {
            saved = decoded
        }
        let normalized = TimetableStore.normalize(saved)
        stationID = normalized.station
        routeID = normalized.routeId
        selectedID = normalized.selected
        zoom = normalized.zoom
        delays = normalized.delays
        clock = normalized.clock
    }

    private static func normalize(_ raw: TimetableSaved) -> TimetableSaved {
        var s = raw
        if !DemoData.stationIDs.contains(s.station) { s.station = "fengtai" }
        let routes = DemoData.routes(for: s.station)
        var route = routes.first(where: { $0.id == s.routeId }) ?? routes[0]
        if route.id != s.routeId {
            s.routeId = route.id
            s.selected = route.trains.first?.id
            s.delays = [:]
        }
        if s.selected == nil || !route.trains.contains(where: { $0.id == s.selected }) {
            s.selected = route.trains.first?.id
        }
        if !(s.zoom >= 1 && s.zoom <= 2) { s.zoom = 1 }
        if !s.clock.speed.isFinite || s.clock.speed <= 0 { s.clock.speed = 1 }
        route = routes.first(where: { $0.id == s.routeId }) ?? routes[0]
        if !route.trains.contains(where: { $0.id == s.selected }) {
            s.selected = route.trains.first?.id
        }
        return s
    }

    private func persist() {
        let saved = TimetableSaved(
            station: stationID, routeId: routeID, selected: selectedID,
            zoom: zoom, delays: delays, clock: clock
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: DemoStorage.timetableKey)
        }
    }

    // MARK: 派生状态

    var routes: [DemoRoute] { DemoData.routes(for: stationID) }

    var route: DemoRoute {
        let list = routes
        return list.first(where: { $0.id == routeID }) ?? list[0]
    }

    var selectedTrain: DemoTrain? {
        route.trains.first(where: { $0.id == selectedID })
    }

    var nowMs: Double {
        DemoClock.nowMs(clock, realNow: now.timeIntervalSince1970 * 1000)
    }

    func delay(for train: DemoTrain) -> Int {
        delays[train.id] ?? 0
    }

    func tick(_ date: Date) {
        // 暂停时不做无意义的重绘；恢复推演时 toggleClock 会同步刷新 now。
        if clock.running { now = date }
    }

    // MARK: 虚拟时钟动作

    func toggleClock() {
        let real = DemoClock.realNowMs()
        clock.toggle(at: real)
        now = Date()
        scrollNonce += 1
        persist()
    }

    func setSpeed(_ speed: Double) {
        let real = DemoClock.realNowMs()
        clock.setSpeed(speed, at: real)
        now = Date()
        persist()
    }

    func jump(hour: Int, minute: Int) {
        let real = DemoClock.realNowMs()
        clock.jump(hour: hour, minute: minute, at: real)
        now = Date()
        scrollNonce += 1
        persist()
    }

    // MARK: 车站 / 线路 / 列车动作（只改本板块副本）

    func setStation(_ id: String) {
        guard DemoData.stationIDs.contains(id) else { return }
        stationID = id
        let list = DemoData.routes(for: id)
        routeID = list.first?.id ?? routeID
        selectedID = list.first?.trains.first?.id
        delays = [:]
        zoom = 1
        scrollNonce += 1
        persist()
    }

    func setRoute(_ id: String) {
        let list = routes
        guard let target = list.first(where: { $0.id == id }) else { return }
        routeID = target.id
        selectedID = target.trains.first?.id
        delays = [:]
        scrollNonce += 1
        persist()
    }

    func selectTrain(_ id: String) {
        guard route.trains.contains(where: { $0.id == id }) else { return }
        selectedID = id
        persist()
    }

    func setZoom(_ value: Double) {
        zoom = max(1, min(2, value))
        scrollNonce += 1
        persist()
    }

    func delayTrain(_ id: String, minutes: Int = 10) {
        delays[id] = (delays[id] ?? 0) + minutes
        selectedID = id
        persist()
    }

    func clearDelay(_ id: String) {
        delays[id] = 0
        selectedID = id
        persist()
    }
}

@MainActor
final class PositionStore: ObservableObject {
    @Published var stationID: String
    @Published var routeID: String
    @Published var selectedID: String?
    @Published var delays: [String: Int]
    @Published var mapMode: String
    @Published var clock: VirtualClock
    @Published var now: Date = Date()
    /// 需要把线路示意横向滚动到当前列车时自增。
    @Published var scrollNonce: Int = 0

    init() {
        let fallback = PositionSaved(
            station: "fengtai",
            routeId: "fg_highspeed",
            selected: "D967",
            delays: [:],
            mapMode: "schematic",
            clock: DemoClock.newClock()
        )
        var saved = fallback
        if let data = UserDefaults.standard.data(forKey: DemoStorage.positionKey),
           let decoded = try? JSONDecoder().decode(PositionSaved.self, from: data) {
            saved = decoded
        }
        let normalized = PositionStore.normalize(saved)
        stationID = normalized.station
        routeID = normalized.routeId
        selectedID = normalized.selected
        delays = normalized.delays
        mapMode = normalized.mapMode
        clock = normalized.clock
    }

    private static func normalize(_ raw: PositionSaved) -> PositionSaved {
        var s = raw
        if !DemoData.stationIDs.contains(s.station) { s.station = "fengtai" }
        let routes = DemoData.routes(for: s.station)
        var route = routes.first(where: { $0.id == s.routeId }) ?? routes[0]
        if route.id != s.routeId {
            s.routeId = route.id
            s.selected = route.trains.first?.id
            s.delays = [:]
        }
        if s.selected == nil || !route.trains.contains(where: { $0.id == s.selected }) {
            s.selected = route.trains.first?.id
        }
        s.mapMode = s.mapMode == "satellite" ? "satellite" : "schematic"
        if !s.clock.speed.isFinite || s.clock.speed <= 0 { s.clock.speed = 1 }
        route = routes.first(where: { $0.id == s.routeId }) ?? routes[0]
        if !route.trains.contains(where: { $0.id == s.selected }) {
            s.selected = route.trains.first?.id
        }
        return s
    }

    private func persist() {
        let saved = PositionSaved(
            station: stationID, routeId: routeID, selected: selectedID,
            delays: delays, mapMode: mapMode, clock: clock
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: DemoStorage.positionKey)
        }
    }

    // MARK: 派生状态

    var routes: [DemoRoute] { DemoData.routes(for: stationID) }

    var route: DemoRoute {
        let list = routes
        return list.first(where: { $0.id == routeID }) ?? list[0]
    }

    var selectedTrain: DemoTrain? {
        route.trains.first(where: { $0.id == selectedID })
    }

    var nowMs: Double {
        DemoClock.nowMs(clock, realNow: now.timeIntervalSince1970 * 1000)
    }

    func delay(for train: DemoTrain) -> Int {
        delays[train.id] ?? 0
    }

    func tick(_ date: Date) {
        if clock.running { now = date }
    }

    // MARK: 虚拟时钟动作

    func toggleClock() {
        let real = DemoClock.realNowMs()
        clock.toggle(at: real)
        now = Date()
        persist()
    }

    func setSpeed(_ speed: Double) {
        let real = DemoClock.realNowMs()
        clock.setSpeed(speed, at: real)
        now = Date()
        persist()
    }

    func jump(hour: Int, minute: Int) {
        let real = DemoClock.realNowMs()
        clock.jump(hour: hour, minute: minute, at: real)
        now = Date()
        persist()
    }

    // MARK: 车站 / 线路 / 列车 / 底图动作（只改本板块副本）

    /// 「设置 → 各板块独立重置」：恢复默认车站 / 线路 / 选中车次 / 晚点 / 底图 / 虚拟时钟。
    func resetToDefaults() {
        stationID = "fengtai"
        routeID = "fg_highspeed"
        selectedID = "D967"
        delays = [:]
        mapMode = "schematic"
        clock = DemoClock.newClock()
        now = Date()
        scrollNonce += 1
        let normalized = PositionStore.normalize(
            PositionSaved(station: stationID, routeId: routeID, selected: selectedID, delays: delays, mapMode: mapMode, clock: clock)
        )
        stationID = normalized.station
        routeID = normalized.routeId
        selectedID = normalized.selected
        delays = normalized.delays
        mapMode = normalized.mapMode
        clock = normalized.clock
        persist()
    }

    func setStation(_ id: String) {
        guard DemoData.stationIDs.contains(id) else { return }
        stationID = id
        let list = DemoData.routes(for: id)
        routeID = list.first?.id ?? routeID
        selectedID = list.first?.trains.first?.id
        delays = [:]
        scrollNonce += 1
        persist()
    }

    func setRoute(_ id: String) {
        let list = routes
        guard let target = list.first(where: { $0.id == id }) else { return }
        routeID = target.id
        selectedID = target.trains.first?.id
        delays = [:]
        scrollNonce += 1
        persist()
    }

    func selectTrain(_ id: String) {
        guard route.trains.contains(where: { $0.id == id }) else { return }
        selectedID = id
        persist()
    }

    func setMapMode(_ mode: String) {
        let next = mode == "satellite" ? "satellite" : "schematic"
        guard next != mapMode else { return }
        mapMode = next
        persist()
    }

    func delayTrain(_ id: String, minutes: Int = 10) {
        delays[id] = (delays[id] ?? 0) + minutes
        selectedID = id
        persist()
    }

    func clearDelay(_ id: String) {
        delays[id] = 0
        selectedID = id
        persist()
    }
}
