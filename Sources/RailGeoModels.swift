import Foundation

// MARK: - 05 列车预警 · 站坐标估算与在途扫描引擎
// 对照网页端 site/geo_satellite_model.js（v1.10.0）与 app.js 中 05 / ALERTS 的
// geoLineEstimatedCoords / geoLineCoordinateRuns / geoCirclePoints / geoLocateTrainAt /
// geoScanAt / alertScanAt / alertHitLineGroups / alertSatelliteScene。
// 全部为按当前北京时间与离线时刻的估算，非实测、非实时、非官方。

struct GeoPoint: Equatable, Sendable {
    let lat: Double
    let lon: Double
}

enum GeoMethod: String, Sendable {
    case known
    case interpolate
    case extrapolate
    case anchor
    case missing
    case mixed

    var label: String {
        switch self {
        case .known: return "OSM 近似坐标"
        case .interpolate: return "站序线性插值"
        case .extrapolate: return "站序线性外推"
        case .anchor: return "贴靠唯一已知站"
        case .missing: return "无法估算"
        case .mixed: return "已知 + 站序估算补全"
        }
    }
}

struct GeoMeta: Decodable {
    struct Counts: Decodable {
        let railStations: Int?
        let stationsWithGeo: Int?
        let stationsWithoutGeo: Int?
        let linesWithCoordStations2Plus: Int?
    }

    let schema: String?
    let builtAt: String?
    let sourceOfficial: Bool?
    let realtime: Bool?
    let coordinateSource: String?
    let coordinateLicense: String?
    let distancesAvailable: Bool?
    let note: String?
    let counts: Counts?
    let defaultBureau: String?
    let defaultLine: String?
}

struct GeoEstimateStats: Sendable {
    var stations = 0
    var known = 0
    var interpolate = 0
    var extrapolate = 0
    var anchor = 0
    var estimated = 0
    var missing = 0
}

struct GeoStationEstimate: Sendable {
    let name: String
    let index: Int
    let lat: Double?
    let lon: Double?
    let estimated: Bool
    let method: GeoMethod
}

struct GeoLineEstimate: Sendable {
    let entries: [GeoStationEstimate]
    let runs: [[GeoPoint]]
    let stats: GeoEstimateStats
}

enum AlertsGeo {
    static let earthRadiusKm: Double = 6371.0088
    static let maxMarkersDefault = 80

    // MARK: 基础

    static func finiteLatLon(_ lat: Double?, _ lon: Double?) -> Bool {
        guard let lat, let lon else { return false }
        return lat.isFinite && lon.isFinite && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
    }

    static func knownPair(_ geo: [String: [Double]], _ name: String) -> (lat: Double, lon: Double)? {
        guard let pair = geo[name], pair.count >= 2 else { return nil }
        let lat = pair[0]
        let lon = pair[1]
        return finiteLatLon(lat, lon) ? (lat, lon) : nil
    }

    /// 按线路站序估算缺失站坐标（与网页端 geoLineEstimatedCoords 一致）。
    static func estimateLine(stations: [String], geo: [String: [Double]]) -> GeoLineEstimate {
        var entries = [GeoStationEstimate?](repeating: nil, count: stations.count)
        var knownIdx: [Int] = []
        for i in 0..<stations.count {
            if let pair = knownPair(geo, stations[i]) {
                entries[i] = GeoStationEstimate(name: stations[i], index: i, lat: pair.lat, lon: pair.lon, estimated: false, method: .known)
                knownIdx.append(i)
            }
        }
        var stats = GeoEstimateStats()
        stats.stations = stations.count
        stats.known = knownIdx.count

        func markMissing(_ i: Int) {
            entries[i] = GeoStationEstimate(name: stations[i], index: i, lat: nil, lon: nil, estimated: false, method: .missing)
            stats.missing += 1
        }
        func fill(_ i: Int, _ lat: Double, _ lon: Double, _ method: GeoMethod) {
            guard finiteLatLon(lat, lon) else {
                markMissing(i)
                return
            }
            entries[i] = GeoStationEstimate(name: stations[i], index: i, lat: lat, lon: lon, estimated: true, method: method)
            switch method {
            case .interpolate: stats.interpolate += 1
            case .extrapolate: stats.extrapolate += 1
            case .anchor: stats.anchor += 1
            default: break
            }
        }

        if knownIdx.isEmpty {
            for i in 0..<stations.count { markMissing(i) }
        } else if knownIdx.count == 1 {
            let a = entries[knownIdx[0]]!
            let alat = a.lat ?? 0
            let alon = a.lon ?? 0
            for i in 0..<stations.count where entries[i] == nil {
                fill(i, alat, alon, .anchor)
            }
        } else {
            for i in 0..<stations.count {
                if entries[i] != nil { continue }
                var prev = -1
                var next = -1
                for k in knownIdx {
                    if k < i {
                        prev = k
                    } else if k > i {
                        next = k
                        break
                    }
                }
                if prev >= 0 && next >= 0 {
                    let a = entries[prev]!
                    let b = entries[next]!
                    let t = Double(i - prev) / Double(next - prev)
                    fill(i, (a.lat ?? 0) + ((b.lat ?? 0) - (a.lat ?? 0)) * t, (a.lon ?? 0) + ((b.lon ?? 0) - (a.lon ?? 0)) * t, .interpolate)
                } else if next >= 0 {
                    let k1 = next
                    let k2 = knownIdx[1]
                    let a = entries[k1]!
                    let b = entries[k2]!
                    let t = Double(k1 - i) / Double(k2 - k1)
                    fill(i, (a.lat ?? 0) + ((a.lat ?? 0) - (b.lat ?? 0)) * t, (a.lon ?? 0) + ((a.lon ?? 0) - (b.lon ?? 0)) * t, .extrapolate)
                } else {
                    let k2 = prev
                    let k1 = knownIdx[knownIdx.count - 2]
                    let a = entries[k2]!
                    let b = entries[k1]!
                    let t = Double(i - k2) / Double(k2 - k1)
                    fill(i, (a.lat ?? 0) + ((a.lat ?? 0) - (b.lat ?? 0)) * t, (a.lon ?? 0) + ((a.lon ?? 0) - (b.lon ?? 0)) * t, .extrapolate)
                }
            }
        }
        stats.estimated = stats.interpolate + stats.extrapolate + stats.anchor

        var finalEntries: [GeoStationEstimate] = []
        finalEntries.reserveCapacity(stations.count)
        var runs: [[GeoPoint]] = []
        var current: [GeoPoint] = []
        for i in 0..<stations.count {
            if entries[i] == nil {
                markMissing(i)
            }
            let e = entries[i]!
            if e.method == .missing || !finiteLatLon(e.lat, e.lon) {
                if !current.isEmpty {
                    runs.append(current)
                    current = []
                }
                finalEntries.append(e)
                continue
            }
            let point = GeoPoint(lat: e.lat ?? 0, lon: e.lon ?? 0)
            finalEntries.append(e)
            current.append(point)
        }
        if !current.isEmpty { runs.append(current) }
        return GeoLineEstimate(entries: finalEntries, runs: runs, stats: stats)
    }

    /// 以 origin 为圆心、radiusKm 为半径的球面圆（64 点，仅用于画阈值圆，不参与距离判定）。
    static func circlePoints(lat: Double, lon: Double, radiusKm: Double, steps: Int = 64) -> [GeoPoint] {
        guard finiteLatLon(lat, lon), radiusKm > 0 else { return [] }
        let n = max(8, min(256, steps))
        let rad = Double.pi / 180
        let phi1 = lat * rad
        let lambda1 = lon * rad
        let delta = radiusKm / earthRadiusKm
        var out: [GeoPoint] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let theta = Double(i) / Double(n) * Double.pi * 2
            let phi2 = asin(sin(phi1) * cos(delta) + cos(phi1) * sin(delta) * cos(theta))
            let lambda2 = lambda1 + atan2(sin(theta) * sin(delta) * cos(phi1), cos(delta) - sin(phi1) * sin(phi2))
            var lon2 = lambda2 / rad
            lon2 = ((lon2 + 540).truncatingRemainder(dividingBy: 360)) - 180
            out.append(GeoPoint(lat: phi2 / rad, lon: lon2))
        }
        return out
    }

    static func haversineKm(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let rad = Double.pi / 180
        let dLat = (lat2 - lat1) * rad
        let dLon = (lon2 - lon1) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * rad) * cos(lat2 * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadiusKm * asin(min(1, sqrt(max(0, a))))
    }

    /// 北京时间（UTC+8）当日分钟数（含秒的小数）。
    static func bjMinuteOfDay(nowMs: Double) -> Double {
        let shifted = nowMs + 8 * 3600 * 1000
        let secOfDay = (shifted / 1000.0).truncatingRemainder(dividingBy: 86400)
        let positive = secOfDay < 0 ? secOfDay + 86400 : secOfDay
        return positive / 60.0
    }

    /// 北京时间 HH:mm:ss。
    static func bjClockText(_ nowMs: Double, seconds: Bool = true) -> String {
        let shifted = nowMs + 8 * 3600 * 1000
        var secOfDay = Int(floor(shifted / 1000.0)) % 86400
        if secOfDay < 0 { secOfDay += 86400 }
        let h = secOfDay / 3600
        let m = (secOfDay % 3600) / 60
        let s = secOfDay % 60
        return seconds ? String(format: "%02d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", h, m)
    }

    /// 分钟 → HH:mm（跨零点：day 1 → 「（次日）」，day ≥ 2 → 「（+N 日）」）。
    static func clockLabel(_ minutes: Double) -> String {
        guard minutes.isFinite else { return "—" }
        var v = minutes.truncatingRemainder(dividingBy: 1440)
        if v < 0 { v += 1440 }
        let label = String(format: "%02d:%02d", Int(floor(v / 60)), Int(floor(v.truncatingRemainder(dividingBy: 60))))
        let day = Int(floor(minutes / 1440))
        if day <= 0 { return label }
        return day == 1 ? "\(label)（次日）" : "\(label)（+\(day) 日）"
    }

    /// 度分秒文本：如 `39°51.500′N 116°19.000′E`。
    static func dmsText(_ lat: Double, _ lon: Double) -> String {
        func part(_ value: Double, _ pos: String, _ neg: String) -> String {
            let a = abs(value)
            var deg = Int(floor(a))
            var min = (a - Double(deg)) * 60
            if min >= 59.9995 {
                min = 0
                deg += 1
            }
            return String(format: "%d°%.3f′%@", deg, min, value < 0 ? neg : pos)
        }
        return "\(part(lat, "N", "S")) \(part(lon, "E", "W"))"
    }

    /// 方向（按车次号末位奇偶推断，与网页端 trainDirectionInfo 一致）。
    static func directionInfo(_ trainNo: String) -> (label: String, arrow: String, hint: String) {
        let digits = trainNo.reversed().first(where: { $0.isNumber })
        guard let d = digits, let n = Int(String(d)) else {
            return ("—", "—", "车次号无法判断方向")
        }
        let up = n % 2 == 0
        return (up ? "上行" : "下行", up ? "↑" : "↓", "接口无方向字段，按车次号末位奇偶推断")
    }

    /// 估算速度：运行段 = 两站直线位移 / 计划运行时分（量级估算，不是实际速度）；停站 = 0。
    static func speedKmh(fromPhase: String, fromDep: Int, toArr: Int, fromCoord: GeoPoint?, toCoord: GeoPoint?) -> Double? {
        if fromPhase != "running" { return 0 }
        let mins = Double(toArr - fromDep)
        guard mins > 0, let a = fromCoord, let b = toCoord else { return nil }
        return haversineKm(a.lat, a.lon, b.lat, b.lon) / mins * 60
    }
}

// MARK: - 预处理数据（线路估算 + 停站解析 + 全国线网描边）

struct AlertStop: Sendable {
    let si: Int
    let arr: Int
    let dep: Int
}

struct AlertPreparedTrain: Sendable {
    let trainNo: String
    let stops: [AlertStop]
    let first: Int
    let last: Int
    let originStation: String?
    let destinationStation: String?
}

struct AlertPreparedLine: Sendable {
    let name: String
    let type: String
    let stations: [String]
    let entries: [GeoStationEstimate]
    let stats: GeoEstimateStats
    let trains: [AlertPreparedTrain]
    let rawTrainRows: Int
    let networkRuns: [[GeoPoint]]
    let hasBBox: Bool
    let minLat: Double
    let maxLat: Double
    let minLon: Double
    let maxLon: Double
}

struct AlertPreparedData: Sendable {
    let lines: [AlertPreparedLine]
    let lineCount: Int
    let totalTrainRows: Int
    let totalRawRows: Int
    let drawableLines: Int
    let knownStations: Int
    let estimatedStations: Int
    let interpolateStations: Int
    let extrapolateStations: Int
    let anchorStations: Int
    let missingStations: Int
    let estimatedLines: Int
    let missingLines: Int
}

enum AlertDataBuilder {
    static func parseStops(_ flat: [Int]) -> [AlertStop] {
        var stops: [AlertStop] = []
        var k = 0
        while k + 2 < flat.count {
            let si = flat[k]
            let arr = flat[k + 1]
            let dep = flat[k + 2]
            if si >= 0 {
                stops.append(AlertStop(si: si, arr: arr, dep: dep))
            }
            k += 3
        }
        return stops
    }

    static func build(dataset: RailDataset, geo: [String: [Double]]) -> AlertPreparedData {
        var lines: [AlertPreparedLine] = []
        lines.reserveCapacity(dataset.lines.count)
        var totalTrainRows = 0
        var totalRawRows = 0
        var drawableLines = 0
        var knownStations = 0
        var estimatedStations = 0
        var interpolateStations = 0
        var extrapolateStations = 0
        var anchorStations = 0
        var missingStations = 0
        var estimatedLines = 0
        var missingLines = 0

        for line in dataset.lines {
            let estimate = AlertsGeo.estimateLine(stations: line.stations, geo: geo)
            let s = estimate.stats
            knownStations += s.known
            estimatedStations += s.estimated
            interpolateStations += s.interpolate
            extrapolateStations += s.extrapolate
            anchorStations += s.anchor
            missingStations += s.missing
            if s.estimated > 0 { estimatedLines += 1 }
            if s.missing > 0 { missingLines += 1 }

            var trains: [AlertPreparedTrain] = []
            trains.reserveCapacity(line.displayTrains.count)
            for t in line.displayTrains {
                let stops = parseStops(t.flat)
                if stops.isEmpty { continue }
                var lastDep = Int.min
                for stop in stops where stop.dep > lastDep { lastDep = stop.dep }
                if lastDep == Int.min { lastDep = stops[stops.count - 1].dep }
                let firstStop = stops[0]
                let lastStop = stops[stops.count - 1]
                let origin = (firstStop.si >= 0 && firstStop.si < line.stations.count) ? line.stations[firstStop.si] : nil
                let dest = (lastStop.si >= 0 && lastStop.si < line.stations.count) ? line.stations[lastStop.si] : nil
                trains.append(AlertPreparedTrain(
                    trainNo: t.code, stops: stops,
                    first: firstStop.arr, last: lastDep,
                    originStation: origin, destinationStation: dest
                ))
            }
            totalTrainRows += trains.count
            totalRawRows += line.trainCount

            let runs = estimate.runs.filter { $0.count >= 2 }
            var minLat = Double.infinity
            var maxLat = -Double.infinity
            var minLon = Double.infinity
            var maxLon = -Double.infinity
            for run in runs {
                for p in run {
                    if p.lat < minLat { minLat = p.lat }
                    if p.lat > maxLat { maxLat = p.lat }
                    if p.lon < minLon { minLon = p.lon }
                    if p.lon > maxLon { maxLon = p.lon }
                }
            }
            let hasBBox = !runs.isEmpty && minLat.isFinite && maxLat.isFinite && minLon.isFinite && maxLon.isFinite
            if hasBBox { drawableLines += 1 }
            lines.append(AlertPreparedLine(
                name: line.name, type: line.type, stations: line.stations,
                entries: estimate.entries, stats: s, trains: trains,
                rawTrainRows: line.trainCount, networkRuns: runs,
                hasBBox: hasBBox,
                minLat: hasBBox ? minLat : 0, maxLat: hasBBox ? maxLat : 0,
                minLon: hasBBox ? minLon : 0, maxLon: hasBBox ? maxLon : 0
            ))
        }

        return AlertPreparedData(
            lines: lines, lineCount: lines.count,
            totalTrainRows: totalTrainRows, totalRawRows: totalRawRows,
            drawableLines: drawableLines,
            knownStations: knownStations, estimatedStations: estimatedStations,
            interpolateStations: interpolateStations, extrapolateStations: extrapolateStations,
            anchorStations: anchorStations, missingStations: missingStations,
            estimatedLines: estimatedLines, missingLines: missingLines
        )
    }
}

// MARK: - 在途列车定位

struct AlertLocatedHit {
    var missing: Bool
    let phase: String
    let stopIndex: Int
    let stationIndex: Int
    let stationName: String
    let fromIndex: Int
    let toIndex: Int
    let fromName: String
    let toName: String
    let arr: Int
    let dep: Int
    let fromDep: Int
    let toArr: Int
    let progress: Double
    var lat: Double
    var lon: Double
    var coordEstimated: Bool
    var estimateMethod: GeoMethod
    var fromCoord: GeoPoint?
    var toCoord: GeoPoint?
}

struct AlertPosition: Identifiable, Sendable {
    let trainNo: String
    let lineName: String
    let lineType: String
    let phase: String
    let stopIndex: Int
    let stationIndex: Int
    let stationName: String
    let fromIndex: Int
    let toIndex: Int
    let fromName: String
    let toName: String
    let arr: Int
    let dep: Int
    let fromDep: Int
    let toArr: Int
    let progress: Double
    let lat: Double
    let lon: Double
    let coordEstimated: Bool
    let estimateMethod: GeoMethod
    let fromCoord: GeoPoint?
    let toCoord: GeoPoint?
    let atMin: Double
    let distanceKm: Double

    var id: String { trainNo }
}

enum AlertLocator {
    /// 对照网页端 geoLocateTrainAt：停站取站坐标；运行段两端坐标齐备才线性插值。
    static func locate(train: AlertPreparedTrain, nowMin: Double, line: AlertPreparedLine) -> AlertLocatedHit? {
        let stops = train.stops
        guard let first = stops.first, let last = stops.last else { return nil }
        if nowMin < Double(first.arr) || nowMin > Double(last.dep) { return nil }

        func point(_ idx: Int) -> (lat: Double, lon: Double, estimated: Bool, method: GeoMethod)? {
            guard idx >= 0, idx < line.entries.count else { return nil }
            let e = line.entries[idx]
            guard e.method != .missing, let lat = e.lat, let lon = e.lon, lat.isFinite, lon.isFinite else { return nil }
            return (lat, lon, e.estimated, e.method)
        }

        for (i, stop) in stops.enumerated() {
            if nowMin >= Double(stop.arr) && nowMin <= Double(stop.dep) {
                let idx = stop.si
                let name = (idx >= 0 && idx < line.stations.count) ? line.stations[idx] : ""
                var hit = AlertLocatedHit(
                    missing: false, phase: "dwell", stopIndex: i,
                    stationIndex: idx, stationName: name,
                    fromIndex: idx, toIndex: idx, fromName: name, toName: name,
                    arr: stop.arr, dep: stop.dep, fromDep: stop.dep, toArr: stop.arr,
                    progress: 0, lat: 0, lon: 0, coordEstimated: false,
                    estimateMethod: .missing, fromCoord: nil, toCoord: nil
                )
                guard let p = point(idx) else {
                    hit.missing = true
                    return hit
                }
                hit.lat = p.lat
                hit.lon = p.lon
                hit.coordEstimated = p.estimated
                hit.estimateMethod = p.method
                return hit
            }
        }

        if stops.count >= 2 {
            for i in 0..<(stops.count - 1) {
                let from = stops[i]
                let to = stops[i + 1]
                guard to.arr > from.dep, nowMin > Double(from.dep), nowMin < Double(to.arr) else { continue }
                let fromName = (from.si >= 0 && from.si < line.stations.count) ? line.stations[from.si] : ""
                let toName = (to.si >= 0 && to.si < line.stations.count) ? line.stations[to.si] : ""
                let progress = (nowMin - Double(from.dep)) / Double(to.arr - from.dep)
                var hit = AlertLocatedHit(
                    missing: false, phase: "running", stopIndex: i,
                    stationIndex: from.si, stationName: "",
                    fromIndex: from.si, toIndex: to.si, fromName: fromName, toName: toName,
                    arr: to.arr, dep: from.dep, fromDep: from.dep, toArr: to.arr,
                    progress: progress, lat: 0, lon: 0, coordEstimated: false,
                    estimateMethod: .missing, fromCoord: nil, toCoord: nil
                )
                guard let p1 = point(from.si), let p2 = point(to.si) else {
                    hit.missing = true
                    return hit
                }
                let c1 = GeoPoint(lat: p1.lat, lon: p1.lon)
                let c2 = GeoPoint(lat: p2.lat, lon: p2.lon)
                let method: GeoMethod = p1.method == p2.method ? p1.method : ((p1.estimated || p2.estimated) ? .mixed : .known)
                hit.lat = c1.lat + (c2.lat - c1.lat) * progress
                hit.lon = c1.lon + (c2.lon - c1.lon) * progress
                hit.fromCoord = c1
                hit.toCoord = c2
                hit.coordEstimated = p1.estimated || p2.estimated
                hit.estimateMethod = method
                return hit
            }
        }
        return nil
    }
}

// MARK: - 扫描结果

struct AlertScanStats: Sendable {
    var lines = 0
    var trainRows = 0
    var rawTrainRows = 0
    var variantsMerged = 0
    var inTransit = 0
    var estimable = 0
    var missingCoord = 0
    var uniqueTrains = 0
    var estimatedCoordRows = 0
    var knownStations = 0
    var estimatedStations = 0
    var interpolateStations = 0
    var extrapolateStations = 0
    var anchorStations = 0
    var missingStations = 0
}

struct AlertLineGroup: Identifiable, Sendable {
    let lineName: String
    let lineType: String
    let positions: [AlertPosition]
    let nearest: AlertPosition
    let minDistanceKm: Double
    let rank: Int

    var id: String { lineName }
}

struct AlertScanResult: Sendable {
    let nowMs: Double
    let baseMin: Double
    let warnKm: Double
    let stats: AlertScanStats
    let positions: [AlertPosition]
    let hits: [AlertPosition]
    let nearest: AlertPosition?
    let lineGroups: [AlertLineGroup]
}

enum AlertScanner {
    /// 跨日时刻容差（分钟）。
    static let timeOffsets: [Double] = [-1440, 0, 1440, 2880]

    static func scan(nowMs: Double, prepared: AlertPreparedData, origin: GeoPoint, warnKm: Double) -> AlertScanResult {
        let baseMin = AlertsGeo.bjMinuteOfDay(nowMs: nowMs)
        var stats = AlertScanStats()
        var positions: [AlertPosition] = []
        positions.reserveCapacity(4096)

        for line in prepared.lines {
            stats.lines += 1
            stats.rawTrainRows += line.rawTrainRows
            let es = line.stats
            stats.knownStations += es.known
            stats.estimatedStations += es.estimated
            stats.interpolateStations += es.interpolate
            stats.extrapolateStations += es.extrapolate
            stats.anchorStations += es.anchor
            stats.missingStations += es.missing

            for train in line.trains {
                stats.trainRows += 1
                var hit: AlertLocatedHit? = nil
                var hitMin = 0.0
                for off in timeOffsets {
                    let candidate = baseMin + off
                    if candidate < Double(train.first) || candidate > Double(train.last) { continue }
                    if let found = AlertLocator.locate(train: train, nowMin: candidate, line: line) {
                        hit = found
                        hitMin = candidate
                        break
                    }
                }
                guard let hit else { continue }
                stats.inTransit += 1
                if hit.missing {
                    stats.missingCoord += 1
                    continue
                }
                stats.estimable += 1
                if hit.coordEstimated { stats.estimatedCoordRows += 1 }
                let dist = AlertsGeo.haversineKm(origin.lat, origin.lon, hit.lat, hit.lon)
                positions.append(AlertPosition(
                    trainNo: train.trainNo, lineName: line.name, lineType: line.type,
                    phase: hit.phase, stopIndex: hit.stopIndex, stationIndex: hit.stationIndex,
                    stationName: hit.stationName, fromIndex: hit.fromIndex, toIndex: hit.toIndex,
                    fromName: hit.fromName, toName: hit.toName,
                    arr: hit.arr, dep: hit.dep, fromDep: hit.fromDep, toArr: hit.toArr,
                    progress: hit.progress, lat: hit.lat, lon: hit.lon,
                    coordEstimated: hit.coordEstimated, estimateMethod: hit.estimateMethod,
                    fromCoord: hit.fromCoord, toCoord: hit.toCoord,
                    atMin: hitMin, distanceKm: dist
                ))
            }
        }

        positions.sort { $0.distanceKm < $1.distanceKm }
        var seen = Set<String>()
        var deduped: [AlertPosition] = []
        deduped.reserveCapacity(positions.count)
        for p in positions where !seen.contains(p.trainNo) {
            seen.insert(p.trainNo)
            deduped.append(p)
        }
        stats.variantsMerged = max(0, stats.rawTrainRows - stats.trainRows)
        stats.uniqueTrains = deduped.count

        let hits = deduped.filter { $0.distanceKm <= warnKm + 1e-9 }
        let groups = lineGroups(hits)
        return AlertScanResult(
            nowMs: nowMs, baseMin: baseMin, warnKm: warnKm, stats: stats,
            positions: deduped, hits: hits, nearest: deduped.first, lineGroups: groups
        )
    }

    /// 按线路聚合阈值内命中：组按各线最近距离升序，同距按线名；组内按距离升序、同距按车次号。
    static func lineGroups(_ hits: [AlertPosition]) -> [AlertLineGroup] {
        struct Builder {
            let lineName: String
            let lineType: String
            var positions: [AlertPosition]
            var nearest: AlertPosition
            var minDistanceKm: Double
        }
        var order: [String] = []
        var byLine: [String: Builder] = [:]
        for p in hits where p.distanceKm.isFinite {
            let name = p.lineName.isEmpty ? "未标注线路" : p.lineName
            if var g = byLine[name] {
                g.positions.append(p)
                if p.distanceKm < g.minDistanceKm {
                    g.minDistanceKm = p.distanceKm
                    g.nearest = p
                }
                byLine[name] = g
            } else {
                order.append(name)
                byLine[name] = Builder(lineName: name, lineType: p.lineType, positions: [p], nearest: p, minDistanceKm: p.distanceKm)
            }
        }
        var groups: [AlertLineGroup] = []
        let sortedNames = order.sorted { lhs, rhs in
            let a = byLine[lhs]?.minDistanceKm ?? .infinity
            let b = byLine[rhs]?.minDistanceKm ?? .infinity
            if a != b { return a < b }
            return lhs.localizedCompare(rhs) == .orderedAscending
        }
        for (idx, name) in sortedNames.enumerated() {
            guard let g = byLine[name] else { continue }
            let sortedPositions = g.positions.sorted { lhs, rhs in
                if lhs.distanceKm != rhs.distanceKm { return lhs.distanceKm < rhs.distanceKm }
                return lhs.trainNo < rhs.trainNo
            }
            groups.append(AlertLineGroup(
                lineName: g.lineName, lineType: g.lineType, positions: sortedPositions,
                nearest: g.nearest, minDistanceKm: g.minDistanceKm, rank: idx + 1
            ))
        }
        return groups
    }
}

// MARK: - 预警卫星图场景（对照 alertSatelliteScene）

struct AlertSatMarker: Identifiable {
    let id: String
    let trainNo: String
    let lat: Double
    let lon: Double
    let lineName: String
    let phase: String
    let distanceKm: Double
    let inThreshold: Bool
    let isNearest: Bool
    let rank: Int
    let segment: [GeoPoint]?
}

struct AlertSatScene {
    let origin: GeoPoint
    let warnKm: Double
    let markers: [AlertSatMarker]
    let shownCount: Int
    let totalHits: Int
    let totalPositions: Int
    let outsideOnly: Bool
    let circle: [GeoPoint]
    let bounds: [GeoPoint]
    let note: String
}

enum AlertGeoScene {
    static func scene(positions: [AlertPosition], origin: GeoPoint, warnKm: Double, focusTrainNo: String?, maxMarkers: Int = AlertsGeo.maxMarkersDefault) -> AlertSatScene? {
        guard AlertsGeo.finiteLatLon(origin.lat, origin.lon), warnKm > 0 else { return nil }
        let valid = positions.filter { AlertsGeo.finiteLatLon($0.lat, $0.lon) && $0.distanceKm.isFinite }
        let hits = valid.filter { $0.distanceKm <= warnKm + 1e-9 }.sorted { $0.distanceKm < $1.distanceKm }
        let nearest = valid.min { $0.distanceKm < $1.distanceKm }
        var picked: [AlertPosition] = hits.isEmpty ? (nearest.map { [$0] } ?? []) : hits
        if let focus = focusTrainNo, !focus.isEmpty, let i = picked.firstIndex(where: { $0.trainNo == focus }), i > 0 {
            let item = picked.remove(at: i)
            picked.insert(item, at: 0)
        }
        let limit = max(1, min(200, maxMarkers))
        let shown = Array(picked.prefix(limit))
        let hitSet = Set(hits.map { $0.trainNo })
        let markers: [AlertSatMarker] = shown.enumerated().map { rank, p in
            var segment: [GeoPoint]? = nil
            if p.phase == "running", let a = p.fromCoord, let b = p.toCoord,
               AlertsGeo.finiteLatLon(a.lat, a.lon), AlertsGeo.finiteLatLon(b.lat, b.lon) {
                segment = [a, b]
            }
            return AlertSatMarker(
                id: "\(p.trainNo)-\(rank)", trainNo: p.trainNo,
                lat: p.lat, lon: p.lon, lineName: p.lineName, phase: p.phase,
                distanceKm: p.distanceKm, inThreshold: hitSet.contains(p.trainNo),
                isNearest: nearest?.trainNo == p.trainNo && nearest?.lineName == p.lineName,
                rank: rank, segment: segment
            )
        }
        let circle = AlertsGeo.circlePoints(lat: origin.lat, lon: origin.lon, radiusKm: warnKm, steps: 72)
        var bounds: [GeoPoint] = [origin]
        for m in markers {
            bounds.append(GeoPoint(lat: m.lat, lon: m.lon))
            if let seg = m.segment { bounds.append(contentsOf: seg) }
        }
        if !circle.isEmpty {
            var i = 0
            while i < circle.count {
                bounds.append(circle[i])
                i += 6
            }
        }
        let note = hits.isEmpty
            ? "阈值内暂无命中；仅以空心样式显示最近的可估算车次，它不在预警范围内。"
            : "圆点为阈值内命中列车的计划位置估算；线路描边仅为估算区间 / 站间虚拟直线，非实测轨迹。"
        return AlertSatScene(
            origin: origin, warnKm: warnKm, markers: markers, shownCount: shown.count,
            totalHits: hits.count, totalPositions: valid.count,
            outsideOnly: hits.isEmpty, circle: circle, bounds: bounds, note: note
        )
    }
}

// MARK: - rail_geo_data.js 解析（只取 RAIL_GEO_META 与 RAIL_STATION_GEO）

enum RailGeoError: LocalizedError {
    case missingSection(String)
    case invalidJSON(String)
    case badResponse
    case http(Int)
    case encoding
    case emptyPayload

    var errorDescription: String? {
        switch self {
        case .missingSection(let name): return "站坐标包缺少 \(name) 导出"
        case .invalidJSON(let name): return "站坐标包 \(name) 解析失败"
        case .badResponse: return "服务器响应无效"
        case .http(let code): return "服务器返回 HTTP \(code)"
        case .encoding: return "站坐标包不是 UTF-8 文本"
        case .emptyPayload: return "站坐标包内容为空"
        }
    }
}

enum RailGeoParser {
    static let metaMarker = "export const RAIL_GEO_META = "
    static let stationsMarker = "export const RAIL_STATION_GEO = "
    static let stationsEndMarker = "\nexport const RAIL_BUREAU_LINES"
    private static let nextExport = "\nexport const "

    static func parse(_ text: String) -> (meta: GeoMeta?, stations: [String: [Double]]) {
        var meta: GeoMeta? = nil
        if let metaStr = slice(text, marker: metaMarker, endMarker: nextExport) {
            meta = try? JSONDecoder().decode(GeoMeta.self, from: Data(metaStr.utf8))
        }
        guard let stationsStr = slice(text, marker: stationsMarker, endMarker: stationsEndMarker) ?? slice(text, marker: stationsMarker, endMarker: nextExport),
              let stations = try? JSONDecoder().decode([String: [Double]].self, from: Data(stationsStr.utf8)) else {
            return (meta, [:])
        }
        return (meta, stations)
    }

    static func slice(_ text: String, marker: String, endMarker: String) -> String? {
        guard let startRange = text.range(of: marker) else { return nil }
        let afterStart = startRange.upperBound
        var endIndex = text.endIndex
        if let nextRange = text.range(of: endMarker, range: afterStart..<text.endIndex) {
            endIndex = nextRange.lowerBound
        }
        var piece = String(text[afterStart..<endIndex])
        piece = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        while piece.hasSuffix(";") {
            piece.removeLast()
            piece = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return piece.isEmpty ? nil : piece
    }
}
