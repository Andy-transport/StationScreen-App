import Foundation
import Combine
import CoreLocation
import UserNotifications
import UIKit

// MARK: - 05 列车预警状态仓库
// 复用 03 的 rail_data.js（Caches/rail_data.js）+ 新增 rail_geo_data.js（Caches/rail_geo_data.js）。
// 本机坐标仅存内存（CoreLocation，点击后定位一次或手动开启后台监测）；阈值偏好才持久化。

enum AlertLocStatus: String {
    case idle
    case requesting
    case ok
    case denied
    case timeout
    case unavailable
    case error

    var label: String {
        switch self {
        case .idle: return "未定位"
        case .requesting: return "定位中…"
        case .ok: return "已定位"
        case .denied: return "授权被拒绝"
        case .timeout: return "定位超时"
        case .unavailable: return "设备暂不可用"
        case .error: return "定位失败"
        }
    }
}

enum AlertDataStatus: Equatable {
    case idle
    case loading
    case ready
    case failed(String)
}

@MainActor
final class AlertsStore: NSObject, ObservableObject {
    static let warnKey = "stationscreen.alerts.warnKm"
    static let monitorKey = "stationscreen.alerts.monitor"
    static let timeOffsets: [Double] = [-1440, 0, 1440, 2880]

    // MARK: 数据状态

    @Published private(set) var geoStatus: AlertDataStatus = .idle
    @Published private(set) var geoMeta: GeoMeta?
    @Published private(set) var geoStationCount: Int = 0
    @Published private(set) var geoIsRefreshing = false
    @Published private(set) var geoLoadedFromCache = false
    @Published private(set) var geoLastError: String?

    @Published private(set) var railStatus: AlertDataStatus = .idle
    @Published private(set) var railIsRefreshing = false
    @Published private(set) var railLoadedFromCache = false
    @Published private(set) var railLastError: String?

    @Published private(set) var prepared: AlertPreparedData?
    @Published private(set) var preparedVersion: Int = 0

    // MARK: 本机坐标（仅内存）

    @Published private(set) var locStatus: AlertLocStatus = .idle
    @Published private(set) var locMessage: String = "尚未请求定位"
    @Published private(set) var locLat: Double?
    @Published private(set) var locLon: Double?
    @Published private(set) var locAccuracy: Double?
    @Published private(set) var locAtMs: Double = 0
    @Published private(set) var locSource: String = "click"
    @Published private(set) var locationPermissionText: String = "未请求"

    // MARK: 阈值（唯一持久化偏好）

    @Published var warnKm: Double {
        didSet {
            UserDefaults.standard.set(warnKm, forKey: AlertsStore.warnKey)
        }
    }

    // MARK: 后台预警监测（默认关闭）

    @Published private(set) var monitorEnabled: Bool = false
    @Published private(set) var monitorRunning: Bool = false
    @Published private(set) var monitorStatusText: String = "已关闭"
    @Published private(set) var monitorMessage: String = ""
    @Published private(set) var notifDenied: Bool = false
    @Published private(set) var notificationPermissionText: String = "未请求"

    // MARK: 扫描结果

    @Published private(set) var scanResult: AlertScanResult?
    @Published private(set) var scene: AlertSatScene?
    @Published private(set) var sceneRevision: Int = 0
    @Published var focusTrainNo: String?
    @Published private(set) var lastScanAtMs: Double = 0
    @Published private(set) var toastMessage: String = ""
    @Published private(set) var toastNonce: Int = 0

    // MARK: 内部

    private(set) var stationsGeo: [String: [Double]] = [:]
    private var railDataset: RailDataset?
    private var started = false
    private var isPreparing = false
    private var lastPreparedRailNonce = -1
    private var lastPreparedGeoNonce = -1
    private var railNonce = 0
    private var geoNonce = 0

    private let locationManager = CLLocationManager()
    private var pendingOnceLocation = false
    private var onceTimeoutTask: Task<Void, Never>?
    private var lastScanCacheKey = ""
    private var lastNotifiedSignature = ""

    override init() {
        let defaults = UserDefaults.standard
        let storedWarn = defaults.object(forKey: AlertsStore.warnKey) as? Double
        warnKm = AlertsStore.normalizeWarnKm(storedWarn)
        monitorEnabled = defaults.bool(forKey: AlertsStore.monitorKey)
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        if monitorEnabled {
            monitorStatusText = "等待中"
        }
        refreshPermissionText()
        refreshNotificationPermissionText()
    }

    // MARK: - 工具

    static func normalizeWarnKm(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 5 }
        let clamped = min(100, max(0.5, value))
        return (clamped * 2).rounded() / 2
    }

    static func warnText(_ value: Double) -> String {
        if abs(value - value.rounded()) < 0.0001 { return String(Int(value.rounded())) }
        return String(format: "%.1f", value)
    }

    private static func describe(_ error: Error) -> String {
        if let e = error as? RailGeoError { return e.errorDescription ?? "\(e)" }
        if let e = error as? RailDataError { return e.errorDescription ?? "\(e)" }
        return (error as NSError).localizedDescription
    }

    var warnText: String { AlertsStore.warnText(warnKm) }

    var locationSourceLabel: String {
        switch locSource {
        case "monitorBg": return "原生后台监测（后台回传）"
        case "monitorFg": return "原生后台监测（前台回传）"
        default: return "点击后一次定位"
        }
    }

    var locTimeText: String {
        guard locAtMs > 0 else { return "—" }
        return AlertsGeo.bjClockText(locAtMs, seconds: true)
    }

    var accuracyText: String {
        guard let acc = locAccuracy else { return "设备未返回" }
        return "约 ±\(Int(acc.rounded())) 米"
    }

    var locStatusLine: String {
        if locStatus == .idle { return "未定位 · 尚未请求定位" }
        if locMessage.isEmpty { return locStatus.label }
        return "\(locStatus.label) · \(locMessage)"
    }

    var lineCount: Int { prepared?.lineCount ?? 0 }
    var trainRowCount: Int { prepared?.totalTrainRows ?? 0 }
    var rawTrainRowCount: Int { prepared?.totalRawRows ?? 0 }

    var dataReady: Bool { geoStatus == .ready && railStatus == .ready && prepared != nil }

    // MARK: - 数据载入

    func activate() {
        if started { return }
        started = true
        Task { await bootstrapGeo() }
        Task { await bootstrapRail() }
    }

    func ensureActivated() { activate() }

    func refreshGeo() { Task { await refreshGeoNow() } }
    func refreshRail() { Task { await refreshRailNow() } }

    private struct GeoParsed: @unchecked Sendable {
        let meta: GeoMeta?
        let stations: [String: [Double]]
    }

    private nonisolated static func parseGeo(_ text: String) async -> GeoParsed {
        await Task.detached(priority: .userInitiated) { () -> GeoParsed in
            let parsed = RailGeoParser.parse(text)
            return GeoParsed(meta: parsed.meta, stations: parsed.stations)
        }.value
    }

    private nonisolated static func parseRail(_ text: String) async -> RailDataset? {
        await Task.detached(priority: .userInitiated) { () -> RailDataset? in
            try? RailDataParser.parse(text)
        }.value
    }

    private func bootstrapGeo() async {
        if let cached = RailGeoRepository.readCacheText() {
            geoStatus = .loading
            let parsed = await AlertsStore.parseGeo(cached)
            if !parsed.stations.isEmpty {
                stationsGeo = parsed.stations
                geoMeta = parsed.meta
                geoStationCount = parsed.stations.count
                geoLoadedFromCache = true
                geoNonce += 1
                geoStatus = .ready
                prepareIfReady()
            } else {
                geoLastError = "本地站坐标缓存解析失败"
            }
        }
        await refreshGeoNow()
    }

    private func refreshGeoNow() async {
        if geoIsRefreshing { return }
        geoIsRefreshing = true
        if geoStatus != .ready { geoStatus = .loading }
        geoLastError = nil
        do {
            let text = try await RailGeoRepository.downloadText()
            let parsed = await AlertsStore.parseGeo(text)
            guard !parsed.stations.isEmpty else { throw RailGeoError.invalidJSON("RAIL_STATION_GEO") }
            RailGeoRepository.writeCache(text)
            stationsGeo = parsed.stations
            geoMeta = parsed.meta
            geoStationCount = parsed.stations.count
            geoLoadedFromCache = false
            geoNonce += 1
            geoStatus = .ready
            prepareIfReady()
            refreshSceneFromScan()
        } catch {
            let message = AlertsStore.describe(error)
            geoLastError = message
            if geoStatus != .ready { geoStatus = .failed(message) }
        }
        geoIsRefreshing = false
    }

    private func bootstrapRail() async {
        if let cached = RailDataRepository.readCacheText() {
            railStatus = .loading
            if let ds = await AlertsStore.parseRail(cached) {
                railDataset = ds
                railLoadedFromCache = true
                railNonce += 1
                railStatus = .ready
                prepareIfReady()
            }
        }
        await refreshRailNow()
    }

    private func refreshRailNow() async {
        if railIsRefreshing { return }
        railIsRefreshing = true
        if railStatus != .ready { railStatus = .loading }
        railLastError = nil
        do {
            let text = try await RailDataRepository.downloadText()
            guard let ds = await AlertsStore.parseRail(text) else {
                throw RailDataError.invalidJSON("RAIL_LINES")
            }
            RailDataRepository.writeCache(text)
            railDataset = ds
            railLoadedFromCache = false
            railNonce += 1
            railStatus = .ready
            prepareIfReady()
            refreshSceneFromScan()
        } catch {
            let message = AlertsStore.describe(error)
            railLastError = message
            if railStatus != .ready { railStatus = .failed(message) }
        }
        railIsRefreshing = false
    }

    private func prepareIfReady() {
        guard let ds = railDataset, !stationsGeo.isEmpty, !isPreparing else { return }
        if prepared != nil, lastPreparedRailNonce == railNonce, lastPreparedGeoNonce == geoNonce { return }
        isPreparing = true
        let geo = stationsGeo
        let rail = railNonce
        let geoN = geoNonce
        Task.detached(priority: .userInitiated) { [weak self] in
            let built = AlertDataBuilder.build(dataset: ds, geo: geo)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.prepared = built
                self.isPreparing = false
                self.lastPreparedRailNonce = rail
                self.lastPreparedGeoNonce = geoN
                self.preparedVersion += 1
                self.lastScanCacheKey = ""
                self.rescan(nowMs: Date().timeIntervalSince1970 * 1000, force: true)
            }
        }
    }

    // MARK: - 定位（点击后一次 / 后台监测）

    func requestLocationOnce() {
        if locStatus == .requesting && !monitorRunning { return }
        ensureActivated()
        guard CLLocationManager.locationServicesEnabled() else {
            locStatus = .unavailable
            locMessage = "位置服务未开启"
            refreshPermissionText()
            return
        }
        let auth = locationManager.authorizationStatus
        switch auth {
        case .notDetermined:
            pendingOnceLocation = true
            locStatus = .requesting
            locMessage = "正在请求定位权限…"
            locationManager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            locStatus = .denied
            locMessage = "请在系统设置中允许「知轨」使用定位"
            refreshPermissionText()
        default:
            beginOneShotLocation()
        }
    }

    private func beginOneShotLocation() {
        pendingOnceLocation = false
        locStatus = .requesting
        locMessage = "定位中…（12 秒超时）"
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.requestLocation()
        onceTimeoutTask?.cancel()
        onceTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            if Task.isCancelled { return }
            guard let self else { return }
            guard self.locStatus == .requesting, !self.monitorRunning else { return }
            self.locStatus = .timeout
            self.locMessage = "12 秒内未取得定位，可重试"
            self.pendingOnceLocation = false
        }
    }

    func clearLocation() {
        onceTimeoutTask?.cancel()
        onceTimeoutTask = nil
        pendingOnceLocation = false
        if monitorEnabled || monitorRunning {
            monitorEnabled = false
            UserDefaults.standard.set(false, forKey: AlertsStore.monitorKey)
        }
        stopMonitorUpdates()
        monitorStatusText = "已关闭"
        locStatus = .idle
        locMessage = "尚未请求定位"
        locLat = nil
        locLon = nil
        locAccuracy = nil
        locAtMs = 0
        locSource = "click"
        focusTrainNo = nil
        scanResult = nil
        scene = nil
        lastScanCacheKey = ""
        lastNotifiedSignature = ""
        showToast("已清除本页内存里的定位坐标与预警结果。")
    }

    /// 离开 05 列车预警时按网页口径清空本页内存里的坐标与结果（开启后台监测时除外）。
    func clearLocationOnLeave() {
        guard !monitorEnabled else { return }
        if locStatus == .idle && locLat == nil && scanResult == nil { return }
        onceTimeoutTask?.cancel()
        onceTimeoutTask = nil
        pendingOnceLocation = false
        stopMonitorUpdates()
        locStatus = .idle
        locMessage = "尚未请求定位"
        locLat = nil
        locLon = nil
        locAccuracy = nil
        locAtMs = 0
        locSource = "click"
        focusTrainNo = nil
        scanResult = nil
        scene = nil
        lastScanCacheKey = ""
        lastNotifiedSignature = ""
    }

    // MARK: 后台预警监测

    func setMonitorEnabled(_ on: Bool) {
        if !on {
            monitorEnabled = false
            UserDefaults.standard.set(false, forKey: AlertsStore.monitorKey)
            stopMonitorUpdates()
            monitorStatusText = "已关闭"
            monitorMessage = ""
            return
        }
        ensureActivated()
        monitorMessage = ""
        guard CLLocationManager.locationServicesEnabled() else {
            monitorEnabled = false
            monitorStatusText = "已关闭 · 位置服务不可用"
            locStatus = .unavailable
            locMessage = "位置服务未开启"
            return
        }
        let auth = locationManager.authorizationStatus
        if auth == .denied || auth == .restricted {
            monitorEnabled = false
            monitorStatusText = "已关闭 · 定位未授权"
            locStatus = .denied
            locMessage = "定位权限被拒绝，无法开启后台监测"
            refreshPermissionText()
            return
        }
        monitorEnabled = true
        UserDefaults.standard.set(true, forKey: AlertsStore.monitorKey)
        requestNotificationPermission()
        if auth == .notDetermined {
            pendingOnceLocation = false
            locStatus = .requesting
            locMessage = "正在请求定位权限…"
            monitorStatusText = "等待授权…"
            locationManager.requestWhenInUseAuthorization()
        } else {
            startMonitorUpdates()
        }
    }

    private func startMonitorUpdates() {
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.distanceFilter = 100
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.showsBackgroundLocationIndicator = true
        locationManager.startUpdatingLocation()
        monitorRunning = true
        monitorStatusText = "监测中"
        if locStatus != .ok {
            locStatus = .requesting
            locMessage = "监测中 · 等待首次定位"
        }
        refreshPermissionText()
    }

    private func stopMonitorUpdates() {
        onceTimeoutTask?.cancel()
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        locationManager.showsBackgroundLocationIndicator = false
        monitorRunning = false
        if locSource != "click" { locSource = "click" }
    }

    private func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch status {
                case .notDetermined:
                    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            self.notifDenied = !granted
                            self.notificationPermissionText = granted ? "已授权" : "已拒绝（仍可监测，但无通知）"
                        }
                    }
                case .denied:
                    self.notifDenied = true
                    self.notificationPermissionText = "已拒绝（仍可监测，但无通知）"
                default:
                    self.notifDenied = false
                    self.notificationPermissionText = "已授权"
                }
            }
        }
    }

    private func refreshNotificationPermissionText() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch status {
                case .denied:
                    self.notifDenied = true
                    self.notificationPermissionText = "已拒绝（仍可监测，但无通知）"
                case .authorized, .provisional, .ephemeral:
                    self.notifDenied = false
                    self.notificationPermissionText = "已授权"
                default:
                    break
                }
            }
        }
    }

    private func refreshPermissionText() {
        let auth = locationManager.authorizationStatus
        switch auth {
        case .authorizedAlways, .authorizedWhenInUse:
            locationPermissionText = locationManager.accuracyAuthorization == .fullAccuracy ? "精确位置（使用期间）" : "大致位置（使用期间）"
        case .denied, .restricted:
            locationPermissionText = "未授权"
        default:
            locationPermissionText = "未请求"
        }
    }

    private func handleAuthorizationChange(_ status: CLAuthorizationStatus) {
        refreshPermissionText()
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            if monitorEnabled && !monitorRunning {
                startMonitorUpdates()
            } else if pendingOnceLocation && !monitorEnabled {
                beginOneShotLocation()
            }
        case .denied, .restricted:
            pendingOnceLocation = false
            if locStatus == .requesting {
                locStatus = .denied
                locMessage = "定位权限被拒绝"
            }
            if monitorEnabled {
                monitorEnabled = false
                UserDefaults.standard.set(false, forKey: AlertsStore.monitorKey)
                stopMonitorUpdates()
                monitorStatusText = "已关闭 · 定位未授权"
            }
        default:
            break
        }
    }

    func handleForeground() {
        if locStatus == .ok {
            rescan(nowMs: Date().timeIntervalSince1970 * 1000, force: true)
        }
    }

    // MARK: - 阈值

    @discardableResult
    func setWarnKm(_ raw: Double, preset: Double? = nil) -> String {
        let next = AlertsStore.normalizeWarnKm(raw)
        let old = warnKm
        warnKm = next
        lastScanCacheKey = ""
        focusTrainNo = nil
        rescan(nowMs: Date().timeIntervalSince1970 * 1000, force: true)
        let note: String
        if let preset {
            note = "已把预警阈值设为 \(AlertsStore.warnText(next)) km，并就地重算预警结果。"
        } else if raw < 0.5 {
            note = "低于下限，已钳制为 0.5 km。"
        } else if raw > 100 {
            note = "高于上限，已钳制为 100 km。"
        } else if abs(next - raw) > 1e-9 {
            note = "已按 0.5 km 步长规整为 \(AlertsStore.warnText(next)) km。"
        } else if abs(next - old) > 1e-9 {
            note = "已按 \(AlertsStore.warnText(next)) km 阈值重算。"
        } else {
            note = "阈值保持 \(AlertsStore.warnText(next)) km，已就地重算。"
        }
        showToast(note)
        return note
    }

    // MARK: - 每秒扫描

    func tick(_ date: Date) {
        rescan(nowMs: date.timeIntervalSince1970 * 1000, force: false)
    }

    private func rescan(nowMs: Double, force: Bool) {
        guard locStatus == .ok, let lat = locLat, let lon = locLon, let prepared else {
            if scanResult != nil { scanResult = nil }
            if scene != nil { scene = nil }
            return
        }
        let key = "\(Int(floor(nowMs / 1000)))|\(lat)|\(lon)|\(locAtMs)|\(warnKm)|\(preparedVersion)"
        if !force, key == lastScanCacheKey, scanResult != nil { return }
        let result = AlertScanner.scan(nowMs: nowMs, prepared: prepared, origin: GeoPoint(lat: lat, lon: lon), warnKm: warnKm)
        applyScan(result)
        lastScanCacheKey = key
    }

    private func applyScan(_ result: AlertScanResult) {
        scanResult = result
        lastScanAtMs = result.nowMs
        let origin = GeoPoint(lat: locLat ?? 0, lon: locLon ?? 0)
        var nextScene = AlertGeoScene.scene(positions: result.positions, origin: origin, warnKm: warnKm, focusTrainNo: focusTrainNo)
        if let focus = focusTrainNo, nextScene != nil, !result.positions.contains(where: { $0.trainNo == focus }) {
            focusTrainNo = nil
            nextScene = AlertGeoScene.scene(positions: result.positions, origin: origin, warnKm: warnKm, focusTrainNo: nil)
        }
        scene = nextScene
        sceneRevision += 1
        maybeNotify(result)
    }

    private func refreshSceneFromScan() {
        guard let result = scanResult, let lat = locLat, let lon = locLon else { return }
        let origin = GeoPoint(lat: lat, lon: lon)
        scene = AlertGeoScene.scene(positions: result.positions, origin: origin, warnKm: warnKm, focusTrainNo: focusTrainNo)
        sceneRevision += 1
        lastScanCacheKey = ""
    }

    func setFocus(_ trainNo: String?) {
        focusTrainNo = trainNo
        refreshSceneFromScan()
    }

    private func maybeNotify(_ result: AlertScanResult) {
        guard monitorEnabled else { return }
        let hits = result.hits
        guard !hits.isEmpty else {
            lastNotifiedSignature = ""
            return
        }
        let top = Array(hits.prefix(3))
        let signature = top.map { $0.trainNo }.joined(separator: ",")
        if signature == lastNotifiedSignature { return }
        lastNotifiedSignature = signature
        guard !notifDenied else { return }
        let content = UNMutableNotificationContent()
        content.title = "知轨 · 列车预警 · 距你 ≤ \(warnText) km"
        let lines = top.map { p -> String in
            "\(p.trainNo) 次 · \(p.lineName) · 距你 \(String(format: "%.2f", p.distanceKm)) km（\(p.phase == "dwell" ? "停站中" : "运行中")，估算）"
        }
        content.body = lines.joined(separator: "\n") + "\n估算 · 非实时 · 非官方，仅供提醒参考"
        content.sound = .default
        let request = UNNotificationRequest(identifier: "stationscreen.alerts.\(signature)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - 设置页重置

    func resetAll() {
        warnKm = 5
        clearLocation()
        monitorMessage = ""
    }

    func showToast(_ text: String) {
        toastMessage = text
        toastNonce += 1
    }
}

// MARK: - CLLocationManagerDelegate（回调转入主线程 / 主 actor）

extension AlertsStore: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.handleAuthorizationChange(status)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let lat = loc.coordinate.latitude
        let lon = loc.coordinate.longitude
        let accuracy = loc.horizontalAccuracy
        let nowMs = Date().timeIntervalSince1970 * 1000
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.onceTimeoutTask?.cancel()
            self.onceTimeoutTask = nil
            let source: String
            if self.monitorRunning {
                source = UIApplication.shared.applicationState == .background ? "monitorBg" : "monitorFg"
            } else {
                source = "click"
            }
            self.applyLocation(lat: lat, lon: lon, accuracy: accuracy, atMs: nowMs, source: source)
            self.refreshPermissionText()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let code = (error as? CLError)?.code
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard self.locStatus == .requesting else { return }
            self.onceTimeoutTask?.cancel()
            switch code {
            case .denied:
                self.locStatus = .denied
                self.locMessage = "定位权限被拒绝"
                self.refreshPermissionText()
            case .locationUnknown:
                self.locStatus = .error
                self.locMessage = "暂时无法确定位置，可重试"
            default:
                self.locStatus = .error
                self.locMessage = message
            }
        }
    }

    private func applyLocation(lat: Double, lon: Double, accuracy: Double, atMs: Double, source: String) {
        guard AlertsGeo.finiteLatLon(lat, lon) else {
            if locStatus == .requesting {
                locStatus = .error
                locMessage = "定位结果无效"
            }
            return
        }
        locLat = lat
        locLon = lon
        locAccuracy = accuracy.isFinite && accuracy > 0 ? accuracy : nil
        locAtMs = atMs
        locSource = source
        locStatus = .ok
        locMessage = "已取得设备软件定位"
        lastScanCacheKey = ""
        rescan(nowMs: atMs, force: true)
    }
}
