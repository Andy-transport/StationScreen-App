import Foundation
import Combine
import SwiftUI

// MARK: - 全国运行图数据仓库：运行时拉取 + 本地缓存（Caches/rail_data.js）
// 不随 IPA 打包 3.4 MB 数据；离线时优先用本地缓存，首次离线且无缓存时由界面回退本地演示推演。

enum RailDataRepository {
    static let sourceURL = URL(string: "http://39.106.52.177:4310/site/rail_data.js")!
    static let sourcePath = "/site/rail_data.js"
    static let cacheFileName = "rail_data.js"

    static func cacheURL() -> URL? {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return dir.appendingPathComponent(cacheFileName)
    }

    static func readCacheText() -> String? {
        guard let url = cacheURL(), let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func writeCache(_ text: String) {
        guard let url = cacheURL(), let data = text.data(using: .utf8) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func downloadText() async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 90
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: sourceURL)
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RailDataError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw RailDataError.http(http.statusCode) }
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { throw RailDataError.encoding }
        guard text.contains("RAIL_LINES") else { throw RailDataError.emptyPayload }
        return text
    }
}

private struct RailTimetableSaved: Codable {
    var railLine: String
    var selected: String?
    var zoom: Double
    var follow: Bool
    var delays: [String: Int]
}

/// 03 运行时刻（全国铁路运行图）独立状态：线路 / 选中车次 / 缩放 / 跟随 / 模拟晚点 / 虚拟时钟。
/// 独立于 01 / 02 / 04，不与其联动。
@MainActor
final class RailTimetableStore: ObservableObject {
    static let storageKey = "stationscreen.rail.timetable"

    enum LoadStatus: Equatable {
        case idle
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var status: LoadStatus = .idle
    @Published private(set) var dataset: RailDataset?
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var lastError: String?
    @Published private(set) var loadedFromCache: Bool = false

    @Published var clock: VirtualClock
    @Published var now: Date = Date()
    @Published var lineName: String
    @Published var selected: String?
    @Published var zoom: Double
    @Published var follow: Bool
    @Published var cx: Double?
    @Published var cy: Double?
    @Published var delays: [String: Int]

    private var started = false

    init() {
        let savedLine = "京沪高速线"
        var saved = RailTimetableSaved(railLine: savedLine, selected: nil, zoom: 1, follow: true, delays: [:])
        if let data = UserDefaults.standard.data(forKey: RailTimetableStore.storageKey),
           let decoded = try? JSONDecoder().decode(RailTimetableSaved.self, from: data) {
            saved = decoded
        }
        lineName = saved.railLine.isEmpty ? savedLine : saved.railLine
        selected = saved.selected
        zoom = (saved.zoom >= 1 && saved.zoom <= 12) ? saved.zoom : 1
        follow = saved.follow
        delays = saved.delays
        // 虚拟时钟每次启动为「当天 08:10:00、1×、运行中」，不持久化走时。
        clock = DemoClock.newClock()
    }

    // MARK: 派生状态

    var nowMs: Double {
        DemoClock.nowMs(clock, realNow: now.timeIntervalSince1970 * 1000)
    }

    var nowMin: Double {
        DemoClock.minuteOfMs(nowMs)
    }

    var currentLine: RailLine? {
        guard let ds = dataset else { return nil }
        if let index = ds.lineIndexByName[lineName], index >= 0, index < ds.lines.count {
            return ds.lines[index]
        }
        return ds.lines.first
    }

    var currentTrain: RailTrain? {
        guard let line = currentLine, let sel = selected else { return nil }
        return line.displayTrains.first(where: { $0.code == sel || $0.rawNo == sel })
    }

    var counts: RailCounts? {
        dataset?.counts
    }

    func delay(for code: String) -> Int {
        delays[code] ?? 0
    }

    func typeLabel(_ type: String) -> String {
        if let ds = dataset { return ds.typeLabel(type) }
        switch type {
        case "high": return "高速"
        case "normal": return "普速"
        case "mixed": return "普高共线"
        default: return type
        }
    }

    func geometry(narrow: Bool, nowMin: Double) -> RailGeometry? {
        guard let line = currentLine, line.isDrawable else { return nil }
        return RailGeometryCalc.make(
            n: line.stations.count, domain: line.domain,
            zoomRaw: zoom, follow: follow, cxInput: cx, cyInput: cy,
            nowMin: nowMin, narrow: narrow
        )
    }

    // MARK: 载入 / 刷新

    func activate() {
        guard !started else { return }
        started = true
        Task { await bootstrap() }
    }

    func refresh() {
        Task { await refreshFromNetwork() }
    }

    private func bootstrap() async {
        if dataset == nil, let cached = RailDataRepository.readCacheText() {
            status = .loading
            do {
                let ds = try await Self.parseInBackground(cached)
                apply(dataset: ds, fromCache: true)
                status = .ready
            } catch {
                lastError = "本地缓存解析失败：\(Self.describe(error))"
            }
        }
        await refreshFromNetwork()
    }

    private static func parseInBackground(_ text: String) async throws -> RailDataset {
        try await Task.detached(priority: .userInitiated) { () -> RailDataset in
            try RailDataParser.parse(text)
        }.value
    }

    private func refreshFromNetwork() async {
        if isRefreshing { return }
        isRefreshing = true
        if dataset == nil { status = .loading }
        lastError = nil
        do {
            let text = try await RailDataRepository.downloadText()
            let ds = try await Self.parseInBackground(text)
            RailDataRepository.writeCache(text)
            apply(dataset: ds, fromCache: false)
            status = .ready
            lastError = nil
        } catch {
            let message = Self.describe(error)
            if dataset == nil {
                status = .failed(message)
            } else {
                lastError = message
            }
        }
        isRefreshing = false
    }

    private static func describe(_ error: Error) -> String {
        if let railError = error as? RailDataError {
            return railError.errorDescription ?? "\(railError)"
        }
        return (error as NSError).localizedDescription
    }

    private func apply(dataset ds: RailDataset, fromCache: Bool) {
        dataset = ds
        loadedFromCache = fromCache
        normalizeSelection()
    }

    private func normalizeSelection() {
        guard let ds = dataset, !ds.lines.isEmpty else { return }
        if ds.lineIndexByName[lineName] == nil {
            let fb = ds.defaultLine
            if ds.lineIndexByName[fb] != nil {
                lineName = fb
            } else {
                lineName = ds.lines.first(where: { $0.isDrawable })?.name ?? ds.lines[0].name
            }
            selected = nil
            delays = [:]
            zoom = 1
            follow = true
            cx = nil
            cy = nil
        }
        if let line = currentLine {
            let trains = line.displayTrains
            if let sel = selected, let match = trains.first(where: { $0.code == sel || $0.rawNo == sel }) {
                selected = match.code
            } else {
                selected = trains.first?.code
            }
        }
        persist()
    }

    // MARK: 虚拟时钟（本板块独立）

    func tick(_ date: Date) {
        if clock.running { now = date }
    }

    func toggleClock() {
        let real = DemoClock.realNowMs()
        clock.toggle(at: real)
        now = Date()
    }

    func setSpeed(_ speed: Double) {
        let real = DemoClock.realNowMs()
        clock.setSpeed(speed, at: real)
        now = Date()
    }

    func jump(hour: Int, minute: Int) {
        let real = DemoClock.realNowMs()
        clock.jump(hour: hour, minute: minute, at: real)
        now = Date()
    }

    // MARK: 线路 / 车次 / 晚点

    func selectLine(_ name: String) {
        guard let ds = dataset, ds.lineIndexByName[name] != nil else { return }
        lineName = name
        if let line = currentLine, line.isDrawable {
            selected = line.displayTrains.first?.code
        } else {
            selected = nil
        }
        delays = [:]
        zoom = 1
        follow = true
        cx = nil
        cy = nil
        persist()
    }

    func selectTrain(_ code: String) {
        guard let line = currentLine, line.displayTrains.contains(where: { $0.code == code }) else { return }
        selected = code
        persist()
    }

    func delayTrain(_ code: String, minutes: Int = 10) {
        delays[code] = (delays[code] ?? 0) + minutes
        selected = code
        persist()
    }

    func clearDelay(_ code: String) {
        delays[code] = 0
        selected = code
        persist()
    }

    // MARK: 缩放 / 平移 / 跟随

    /// 「设置 → 各板块独立重置」：恢复默认线路 / 缩放 / 跟随 / 晚点 / 虚拟时钟并写回存档。
    func resetToDefaults() {
        lineName = "京沪高速线"
        selected = nil
        zoom = 1
        follow = true
        cx = nil
        cy = nil
        delays = [:]
        clock = DemoClock.newClock()
        now = Date()
        normalizeSelection()
        persist()
    }

    func zoomIn() {
        setZoomKeepingCenter(zoom * 1.5)
    }

    func zoomOut() {
        setZoomKeepingCenter(zoom / 1.5)
    }

    private func setZoomKeepingCenter(_ raw: Double) {
        let next = max(1, min(12, raw))
        if next <= 1.0001 {
            zoom = 1
            follow = true
            cx = nil
            cy = nil
        } else {
            zoom = (next * 100).rounded() / 100
        }
        persist()
    }

    func resetAll() {
        zoom = 1
        follow = true
        cx = nil
        cy = nil
        persist()
    }

    func toggleFollow() {
        follow.toggle()
        if follow { cy = nil }
        persist()
    }

    func pan(cx newCx: Double, cy newCy: Double) {
        guard let line = currentLine, line.isDrawable else { return }
        let z = max(1, min(12, zoom))
        let n = max(line.stations.count, 2)
        let spanS = Double(n - 1) / z
        let spanT = line.domain.span / z
        let minCx = spanS / 2
        let maxCx = max(minCx, Double(n - 1) - spanS / 2)
        let minCy = line.domain.start + spanT / 2
        let maxCy = max(minCy, line.domain.end - spanT / 2)
        follow = false
        cx = max(minCx, min(maxCx, newCx))
        cy = max(minCy, min(maxCy, newCy))
        persist()
    }

    func applyPinch(baseZoom: Double, baseCx: Double, baseCy: Double, anchorX: Double, anchorY: Double, magnification: Double, narrow: Bool) {
        guard let line = currentLine, line.isDrawable else { return }
        let n = max(line.stations.count, 2)
        let dom = line.domain
        let nextZoom = (max(1, min(12, baseZoom * magnification)) * 100).rounded() / 100
        if nextZoom <= 1.0001 {
            zoom = 1
            follow = true
            cx = nil
            cy = nil
            persist()
            return
        }
        let d = RailGeometryCalc.dimensions(narrow: narrow)
        let plotW = d.W - d.padL - d.padR
        let plotH = d.H - d.padT - d.padB
        let spanS0 = Double(n - 1) / baseZoom
        let spanT0 = dom.span / baseZoom
        let sx0 = baseCx - spanS0 / 2
        let sx1 = baseCx + spanS0 / 2
        let t0 = baseCy - spanT0 / 2
        let t1 = baseCy + spanT0 / 2
        let fx = max(0, min(1, (anchorX - d.padL) / plotW))
        let fy = max(0, min(1, (anchorY - d.padT) / plotH))
        let sa = sx0 + fx * (sx1 - sx0)
        let ta = t0 + fy * (t1 - t0)
        let spanS1 = Double(n - 1) / nextZoom
        let spanT1 = dom.span / nextZoom
        var ncx = sa + (0.5 - fx) * spanS1
        var ncy = ta + (0.5 - fy) * spanT1
        let minCx = spanS1 / 2
        let maxCx = max(minCx, Double(n - 1) - spanS1 / 2)
        let minCy = dom.start + spanT1 / 2
        let maxCy = max(minCy, dom.end - spanT1 / 2)
        ncx = max(minCx, min(maxCx, ncx))
        ncy = max(minCy, min(maxCy, ncy))
        zoom = nextZoom
        follow = false
        cx = ncx
        cy = ncy
        persist()
    }

    // MARK: 持久化（UserDefaults）

    func persist() {
        let saved = RailTimetableSaved(railLine: lineName, selected: selected, zoom: zoom, follow: follow, delays: delays)
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: RailTimetableStore.storageKey)
        }
    }
}
