import Foundation
import SwiftUI

@MainActor
final class AppStore: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case info
        case board
        case timetable
        case position
        case alerts
        case settings

        var id: String { rawValue }

        /// 原生底栏的 5 个标签（设置不在底栏，改走顶部栏右上角齿轮）。
        static let tabModes: [Mode] = [.info, .board, .timetable, .position, .alerts]

        var eyebrow: String {
            switch self {
            case .info: return "01 / STATION LIVE"
            case .board: return "02 / SHOWBOARD"
            case .timetable: return "03 / TIMETABLE"
            case .position: return "04 / POSITION"
            case .alerts: return "05 / ALERTS"
            case .settings: return "CONFIGURATION / SETTINGS"
            }
        }

        var title: String {
            switch self {
            case .info: return "车站信息"
            case .board: return "车站大屏"
            case .timetable: return "列车运行时刻"
            case .position: return "列车位置"
            case .alerts: return "列车预警"
            case .settings: return "设置与关于"
            }
        }

        var subtitle: String {
            switch self {
            case .info:
                return "非官方 12306 小程序接口代理 · 不含正晚点"
            case .board:
                return "左列上行 · 右列下行 · 1 小时内检票 / 候车优先（本地推断）"
            case .timetable:
                return "全国铁路运行图：站序与时刻来自路路通离线包（非官方、非实时）；横轴沿底部为站序，右侧纵轴为时间（向下流动）。本站时钟是虚拟推演，不关联大屏或位置板块。"
            case .position:
                return "线路示意或卫星底图：站点为近似演示坐标，列车位置为本地推演，非真实定位"
            case .alerts:
                return "全国离线时刻 × 站坐标：已知近似坐标来自 OSM，缺站坐标按线路站序估算补全（04 与 05 共用）；按当前北京时间估算在途列车位置，再与设备软件定位做 haversine 直线距离筛选。全部为估算，非实测、非实时、非官方、非保证；仅点击后定位一次或开启后台监测，坐标只存本机内存。"
            case .settings:
                return "11 套主题配色 · 界面字号与动效 · 广播与预警偏好 · 离线数据与缓存 · 关于与数据边界"
            }
        }

        /// 底部标签栏标题（原生底栏 5 格：信息 / 大屏 / 时刻 / 位置 / 预警）。
        var tabTitle: String {
            switch self {
            case .info: return "信息"
            case .board: return "大屏"
            case .timetable: return "时刻"
            case .position: return "位置"
            case .alerts: return "预警"
            case .settings: return "设置"
            }
        }

        /// 底部标签栏 SF Symbol。
        var tabIcon: String {
            switch self {
            case .info: return "list.bullet.rectangle"
            case .board: return "rectangle.split.2x1"
            case .timetable: return "chart.xyaxis.line"
            case .position: return "location.north.line"
            case .alerts: return "exclamationmark.triangle"
            case .settings: return "gearshape"
            }
        }
    }

    enum Scope: String, CaseIterable, Identifiable {
        case all
        case origin
        case terminal
        case through

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "全部"
            case .origin: return "始发"
            case .terminal: return "终到"
            case .through: return "经停"
            }
        }
    }

    struct StationSlot {
        var payload: TrainsResponse?
        var error: String = ""
        var loading: Bool = false
        var lastAttempt: Date?
    }

    struct DirectoryInfo {
        var loading = false
        var loaded = false
        var count = 2
        var sourceName = "内置两站（全国目录尚未读取）"
        var fetchedAt = ""
        var sha256 = ""
        var error = ""
    }

    struct ResolvedCounts {
        let total: Int
        let originating: Int
        let terminating: Int
        let through: Int
        let withPlatform: Int
        let missingPlatform: Int
    }

    static let refreshInterval: TimeInterval = 45
    static let retryInterval: TimeInterval = 12
    static let stationSearchLimit = 60
    private static let stationDefaultsKey = "stationscreen.station"

    @Published var mode: Mode = .info
    @Published var stations: [Station] = Station.quickFallback
    @Published var directory = DirectoryInfo()
    @Published var selectedStationID: String = "fengtai"
    @Published var slots: [String: StationSlot] = [:]
    @Published var now: Date = Date()
    @Published var pagerAnchor: Date = Date()
    @Published var showPicker = false
    @Published var showSettings = false
    @Published var infoQuery = ""
    @Published var infoScope: Scope = .all
    @Published var infoHidePast = false
    @Published var boardSide: BoardRules.Direction = .up

    private let api = APIClient()
    private var didStart = false

    init() {
        if let saved = UserDefaults.standard.string(forKey: AppStore.stationDefaultsKey), !saved.isEmpty {
            selectedStationID = saved
        }
    }

    // MARK: - 派生状态

    var currentStation: Station {
        stations.first(where: { $0.id == selectedStationID }) ?? Station.quickFallback[0]
    }

    var currentSlot: StationSlot {
        slots[selectedStationID] ?? StationSlot()
    }

    var quickStations: [Station] {
        ["fengtai", "harbin"].compactMap { id in stations.first(where: { $0.id == id }) }
    }

    var isCurrentStationQuick: Bool {
        Station.quickIDs.contains(selectedStationID)
    }

    // MARK: - 生命周期与定时器

    func start() {
        guard !didStart else { return }
        didStart = true
        Task { [weak self] in
            await self?.loadDirectory()
            await self?.refreshTrains(force: false)
        }
    }

    /// 每秒由界面时钟驱动：更新时间、触发 45 秒自动刷新 / 12 秒失败重试 / 20 秒翻页。
    func tick(_ date: Date) {
        now = date
        autoRefreshIfNeeded()
    }

    private func autoRefreshIfNeeded() {
        let slot = currentSlot
        guard !slot.loading else { return }
        if let last = slot.lastAttempt {
            let interval = slot.error.isEmpty ? AppStore.refreshInterval : AppStore.retryInterval
            if now.timeIntervalSince(last) < interval { return }
        }
        Task { [weak self] in
            await self?.refreshTrains(force: false)
        }
    }

    func setMode(_ newMode: Mode) {
        if newMode == .board && mode != .board {
            pagerAnchor = Date()
        }
        mode = newMode
    }

    // MARK: - 全国车站目录

    func loadDirectory() async {
        guard !directory.loading else { return }
        directory.loading = true
        defer { directory.loading = false }
        do {
            let response = try await api.fetchStations()
            guard !response.stations.isEmpty else {
                throw APIError.server(response.error ?? "车站目录为空")
            }
            var list = response.stations
            // 目录中若缺失 fengtai / harbin（快捷站），用内置两站兜底补齐。
            for quick in Station.quickFallback where !list.contains(where: { $0.id == quick.id }) {
                list.insert(quick, at: 0)
            }
            stations = list
            directory.loaded = true
            directory.count = response.count ?? list.count
            directory.sourceName = response.sourceName ?? "12306 车站名称字典快照"
            directory.fetchedAt = response.fetchedAt ?? ""
            directory.sha256 = response.sha256 ?? ""
            directory.error = response.fallback == true ? "全国车站目录快照不可用，已回退内置两站快捷" : ""
            if !stations.contains(where: { $0.id == selectedStationID }) {
                selectStation("fengtai", refresh: false)
            }
        } catch {
            directory.loaded = true
            directory.error = error.localizedDescription
            directory.sourceName = "内置两站（全国目录不可用）"
            directory.count = stations.count
        }
    }

    // MARK: - 车次数据

    func refreshTrains(force: Bool) async {
        let id = selectedStationID
        var slot = slots[id] ?? StationSlot()
        if slot.loading { return }
        if !force, let last = slot.lastAttempt {
            let interval = slot.error.isEmpty ? AppStore.refreshInterval : AppStore.retryInterval
            if Date().timeIntervalSince(last) < interval { return }
        }
        slot.loading = true
        slot.lastAttempt = Date()
        slots[id] = slot

        do {
            let response = try await api.fetchTrains(stationID: id)
            var updated = slots[id] ?? StationSlot()
            updated.loading = false
            if response.ok == false {
                throw APIError.server(response.error ?? "车次接口返回错误")
            }
            if let returned = response.station?.id, !returned.isEmpty, returned != id {
                throw APIError.server("车次接口返回的车站与请求不一致")
            }
            updated.payload = response
            updated.error = ""
            slots[id] = updated
        } catch {
            var updated = slots[id] ?? StationSlot()
            updated.loading = false
            updated.error = error.localizedDescription
            slots[id] = updated
        }
    }

    /// 01 车站信息 · 独立重置（筛选、搜索、隐藏已发，回到北京丰台）。
    func resetInfo() {
        infoQuery = ""
        infoScope = .all
        infoHidePast = false
        selectStation("fengtai", refresh: true)
    }

    /// 02 车站大屏 · 独立重置（方向回到上行，翻页锚点归零）。
    func resetBoard() {
        boardSide = .up
        pagerAnchor = Date()
    }

    func selectStation(_ id: String, refresh: Bool = true) {
        guard !id.isEmpty else { return }
        selectedStationID = id
        UserDefaults.standard.set(id, forKey: AppStore.stationDefaultsKey)
        pagerAnchor = Date()
        showPicker = false
        if refresh {
            Task { [weak self] in
                await self?.refreshTrains(force: false)
            }
        }
    }

    // MARK: - 01 车站信息筛选

    func filteredTrains(for payload: TrainsResponse) -> [Train] {
        var rows = payload.trains
        switch infoScope {
        case .all:
            break
        case .origin:
            rows = rows.filter { $0.originAtStation }
        case .terminal:
            rows = rows.filter { $0.terminatesAtStation }
        case .through:
            rows = rows.filter { !$0.originAtStation && !$0.terminatesAtStation }
        }
        if infoHidePast {
            let dateKey = payload.date
            let current = now
            rows = rows.filter { train in
                let key = BoardRules.trainStatus(train, boardDate: dateKey, now: current).key
                return key != "departed" && key != "arrived"
            }
        }
        let query = infoQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            rows = rows.filter { train in
                let fields: [String] = [
                    train.trainNo,
                    train.origin ?? "",
                    train.destination ?? "",
                    train.type,
                    train.platform ?? ""
                ]
                return fields.contains { $0.lowercased().contains(query) }
            }
        }
        return rows
    }

    func resolvedCounts(for payload: TrainsResponse) -> ResolvedCounts {
        let trains = payload.trains
        let total = payload.counts?.total ?? trains.count
        let originating = payload.counts?.originating ?? trains.filter { $0.originAtStation }.count
        let terminating = payload.counts?.terminating ?? trains.filter { $0.terminatesAtStation }.count
        let through = payload.counts?.through ?? trains.filter { !$0.originAtStation && !$0.terminatesAtStation }.count
        let withPlatform = payload.counts?.withPlatform ?? trains.filter { !(($0.platform ?? "").isEmpty) }.count
        let missingPlatform = payload.counts?.missingPlatform ?? max(0, total - withPlatform)
        return ResolvedCounts(
            total: total, originating: originating, terminating: terminating,
            through: through, withPlatform: withPlatform, missingPlatform: missingPlatform
        )
    }

    // MARK: - 全国车站搜索（站名 / 拼音 / 缩写 / 电报码 / id）

    func searchStations(_ rawQuery: String) -> [Station] {
        let query = rawQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
        guard !query.isEmpty else { return [] }
        var ranked: [(station: Station, rank: Int)] = []
        for station in stations {
            let rank = AppStore.searchRank(station, query: query)
            if rank < 99 { ranked.append((station, rank)) }
        }
        ranked.sort { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            if lhs.station.index != rhs.station.index { return lhs.station.index < rhs.station.index }
            return lhs.station.id < rhs.station.id
        }
        return Array(ranked.prefix(AppStore.stationSearchLimit).map { $0.station })
    }

    private static func searchRank(_ station: Station, query: String) -> Int {
        let fields = [
            station.id, station.code, station.name, station.full,
            station.pinyin, station.shortPinyin, station.searchAbbr
        ]
        var best = 99
        for raw in fields {
            let value = raw.lowercased()
            if value.isEmpty { continue }
            if value == query {
                best = min(best, 0)
            } else if value.hasPrefix(query) {
                best = min(best, 1)
            } else if value.contains(query) {
                best = min(best, 2)
            }
        }
        let city = station.city.lowercased()
        if !city.isEmpty && city.contains(query) {
            best = min(best, 3)
        }
        return best
    }

    // MARK: - 文案辅助

    func nextRefreshText(for slot: StationSlot) -> String {
        guard let last = slot.lastAttempt else { return "—" }
        let interval = slot.error.isEmpty ? AppStore.refreshInterval : AppStore.retryInterval
        let remaining = max(0, Int(ceil(interval - now.timeIntervalSince(last))))
        return "\(remaining) 秒"
    }

    func ageText(for payload: TrainsResponse) -> String {
        guard let ms = payload.fetchedAtMs else { return "—" }
        let seconds = max(0, Int((now.timeIntervalSince1970 * 1000 - ms) / 1000))
        if seconds < 60 { return "\(seconds) 秒前" }
        return "\(seconds / 60) 分钟前"
    }

    func fetchedClockText(for payload: TrainsResponse) -> String {
        if let ms = payload.fetchedAtMs {
            return BoardRules.bjClockText(Date(timeIntervalSince1970: ms / 1000))
        }
        if let raw = payload.fetchedAt, !raw.isEmpty { return raw }
        return "—"
    }
}
