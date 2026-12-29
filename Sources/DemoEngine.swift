import Foundation
import SwiftUI

// MARK: - 虚拟时钟（对照网页端 newClock / getNowMs / snapshotClock / minuteOfMs）
// 每个板块（03 运行时刻、04 列车位置）各自持有独立的一份时钟与副本，互不联动。

struct VirtualClock: Codable, Equatable {
    /// 虚拟时刻（Unix 毫秒）。
    var baseMs: Double
    /// 上一次快照时的真实时间（Unix 毫秒）。
    var epochMs: Double
    var running: Bool
    var speed: Double

    func nowMs(at realNow: Double) -> Double {
        baseMs + (running ? (realNow - epochMs) * speed : 0)
    }

    mutating func snapshot(at realNow: Double) {
        baseMs = nowMs(at: realNow)
        epochMs = realNow
    }

    mutating func toggle(at realNow: Double) {
        if running {
            snapshot(at: realNow)
            running = false
        } else {
            epochMs = realNow
            running = true
        }
    }

    mutating func setSpeed(_ newSpeed: Double, at realNow: Double) {
        snapshot(at: realNow)
        speed = newSpeed
        epochMs = realNow
    }

    /// 取当前虚拟日期，把时分秒设为 hh:mm:00，并从此刻继续推演。
    mutating func jump(hour: Int, minute: Int, at realNow: Double) {
        let cal = Calendar.current
        let current = Date(timeIntervalSince1970: nowMs(at: realNow) / 1000)
        var comps = cal.dateComponents([.year, .month, .day], from: current)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        comps.nanosecond = 0
        let target = cal.date(from: comps) ?? current
        baseMs = target.timeIntervalSince1970 * 1000
        epochMs = realNow
        running = true
    }
}

enum DemoClock {
    static func realNowMs(_ date: Date = Date()) -> Double {
        date.timeIntervalSince1970 * 1000
    }

    /// newClock()：当天 08:10:00 起，1× 运行。
    static func newClock(_ date: Date = Date()) -> VirtualClock {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: date)
        comps.hour = 8
        comps.minute = 10
        comps.second = 0
        comps.nanosecond = 0
        let target = cal.date(from: comps) ?? date
        return VirtualClock(
            baseMs: target.timeIntervalSince1970 * 1000,
            epochMs: realNowMs(date),
            running: true,
            speed: 1
        )
    }

    static func nowMs(_ clock: VirtualClock, realNow: Double) -> Double {
        clock.nowMs(at: realNow)
    }

    /// "2026.12.30 周三"
    static func dateAndWeekday(_ ms: Double) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let c = Calendar.current.dateComponents([.year, .month, .day, .weekday], from: d)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let idx = min(max((c.weekday ?? 1) - 1, 0), 6)
        return String(format: "%04d.%02d.%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0) + " " + weekdays[idx]
    }

    /// "08:10:04" / "08:10"
    static func clockText(_ ms: Double, seconds: Bool = true) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: d)
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        return seconds ? hm + String(format: ":%02d", c.second ?? 0) : hm
    }

    /// 自 00:00 起的分钟数（带秒的小数），网页端 minuteOfMs。
    static func minuteOfMs(_ ms: Double) -> Double {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: d)
        return Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) + Double(c.second ?? 0) / 60.0
    }

    static func hourMinute(_ ms: Double) -> (hour: Int, minute: Int) {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0, c.minute ?? 0)
    }
}

// MARK: - 运行状态与位置推演（对照网页端 routeStatus / trainPositionInfo）

enum DemoStatusColor {
    case green, cyan, blue, orange, gray

    var color: Color {
        switch self {
        case .green: return Theme.green
        case .cyan: return Theme.cyan
        case .blue: return Theme.blue
        case .orange: return Theme.orange
        case .gray: return Theme.gray
        }
    }
}

struct DemoStatus: Equatable {
    let key: String
    let label: String
    let color: DemoStatusColor
}

/// 停站带时刻与线路顺序下标 i 的站点（对应网页端 stopsWithTimes 的元素）。
struct TimedStop: Hashable {
    let station: String
    let a: Int?
    let d: Int?
    let i: Int
}

struct DemoPositionInfo: Equatable {
    /// arrived / stopped / running / waiting
    let phase: String
    let label: String
    let colorKey: String
    let idx: Int
    let from: Int
    let to: Int
    let progress: Double

    var isRunning: Bool { phase == "running" }
    var isArrived: Bool { phase == "arrived" }
}

enum DemoEngine {
    /// 推演晚点（分钟），有晚点时列车线改用橙色 #ff9b4c。
    static func trainColor(_ train: DemoTrain, delay: Int) -> Color {
        delay > 0 ? Theme.orange : train.tone.color
    }

    static func stopsWithTimes(_ train: DemoTrain) -> [TimedStop] {
        train.stops.enumerated().map { idx, s in
            TimedStop(station: s.station, a: s.arr, d: s.dep, i: idx)
        }
    }

    /// 按首末站时刻归一方向：若首站发时 > 末站到时则反转为实际行进顺序。
    static func travelOrder(_ train: DemoTrain) -> [TimedStop] {
        let arr = stopsWithTimes(train)
        guard let first = arr.first, let last = arr.last else { return arr }
        let firstT = first.d ?? first.a
        let lastT = last.a ?? last.d
        if let f = firstT, let l = lastT, f > l {
            return arr.reversed()
        }
        return arr
    }

    static func routeStatus(_ train: DemoTrain, nowMin: Double, delay: Int) -> DemoStatus {
        let stops = travelOrder(train)
        guard let first = stops.first, let last = stops.last else {
            return DemoStatus(key: "unknown", label: "停站中", color: .cyan)
        }
        let d = Double(delay)
        let firstMove = Double((first.d ?? first.a ?? 0)) + d
        let finish = Double((last.a ?? last.d ?? 0)) + d
        let firstArrival = Double((first.a ?? first.d ?? 0)) + d

        if delay > 0 && nowMin < finish {
            return DemoStatus(key: "delayed", label: "晚点 +\(delay) 分", color: .orange)
        }
        if nowMin >= finish {
            return DemoStatus(key: "arrived", label: "已到达", color: .gray)
        }
        if nowMin < firstArrival - 30 {
            return DemoStatus(key: "waiting", label: "待发", color: .blue)
        }
        if nowMin < firstArrival {
            return DemoStatus(key: "waiting", label: "候车", color: .blue)
        }
        for s in stops {
            if let a = s.a, let dep = s.d,
               nowMin >= Double(a) + d && nowMin < Double(dep) + d {
                return DemoStatus(key: "stopped", label: "停站中", color: .cyan)
            }
        }
        if nowMin < firstMove {
            return DemoStatus(key: "waiting", label: "候车", color: .blue)
        }
        if stops.count >= 2 {
            for i in 0..<(stops.count - 1) {
                let from = Double((stops[i].d ?? stops[i].a ?? 0)) + d
                let to = Double((stops[i + 1].a ?? stops[i + 1].d ?? 0)) + d
                if nowMin >= from && nowMin < to {
                    return DemoStatus(key: "running", label: "运行中", color: .green)
                }
            }
        }
        return DemoStatus(key: "unknown", label: "停站中", color: .cyan)
    }

    static func positionInfo(_ train: DemoTrain, route: DemoRoute, nowMin: Double, delay: Int) -> DemoPositionInfo? {
        let stops = travelOrder(train)
        guard let first = stops.first, let last = stops.last else { return nil }
        let d = Double(delay)
        let firstMove = Double((first.d ?? first.a ?? 0)) + d
        let lastArr = Double((last.a ?? last.d ?? 0)) + d

        if nowMin >= lastArr {
            return DemoPositionInfo(phase: "arrived", label: "已到达", colorKey: "gray", idx: last.i, from: last.i, to: last.i, progress: 1)
        }
        for s in stops {
            if let a = s.a,
               nowMin >= Double(a) + d && nowMin < Double(s.d ?? s.a ?? 0) + d {
                return DemoPositionInfo(phase: "stopped", label: "停站中", colorKey: "cyan", idx: s.i, from: s.i, to: s.i, progress: 0)
            }
        }
        if stops.count >= 2 {
            for i in 0..<(stops.count - 1) {
                let fromT = Double((stops[i].d ?? stops[i].a ?? 0)) + d
                let toT = Double((stops[i + 1].a ?? stops[i + 1].d ?? 0)) + d
                if nowMin >= fromT && nowMin < toT {
                    let p = (nowMin - fromT) / max(0.001, toT - fromT)
                    return DemoPositionInfo(
                        phase: "running", label: "运行中", colorKey: "green",
                        idx: stops[i].i, from: stops[i].i, to: stops[i + 1].i, progress: p
                    )
                }
            }
        }
        if nowMin >= firstMove - 30 && nowMin < firstMove {
            return DemoPositionInfo(phase: "waiting", label: "候车", colorKey: "blue", idx: first.i, from: first.i, to: first.i, progress: 0)
        }
        if nowMin < firstMove - 30 { return nil }
        return DemoPositionInfo(phase: "stopped", label: "停站中", colorKey: "cyan", idx: first.i, from: first.i, to: first.i, progress: 0)
    }

    /// 运行图时间范围：所有列车到发时刻 ± 晚点，向外放宽 45 分钟后取整到 30 分钟边界。
    static func diagramTimes(route: DemoRoute, delays: [String: Int]) -> (start: Int, end: Int) {
        var minV = 9999
        var maxV = -1
        for train in route.trains {
            let delay = delays[train.id] ?? 0
            for stop in train.stops {
                if let a = stop.arr {
                    minV = min(minV, a + delay)
                    maxV = max(maxV, a + delay)
                }
                if let d = stop.dep {
                    minV = min(minV, d + delay)
                    maxV = max(maxV, d + delay)
                }
            }
        }
        guard maxV >= 0 else { return (0, 1440) }
        let start = max(0, Int(floor(Double(minV - 45) / 30.0)) * 30)
        let end = Int(ceil(Double(maxV + 45) / 30.0)) * 30
        return (start, max(end, start + 30))
    }
}

// MARK: - 卫星底图 Web Mercator / XYZ 瓦片数学（对照网页端 satellite_map.js）

struct SatView: Equatable {
    var lat: Double
    var lon: Double
    var zoom: Double
}

struct SatTile: Identifiable {
    let z: Int
    let x: Int
    let y: Int
    let key: String
    let url: String
    let left: Double
    let top: Double
    let size: Double

    var id: String { key }
}

enum SatMapMath {
    static let tileSize: Double = 256
    static let minZoom: Double = 3
    static let maxZoom: Double = 18
    static let maxLat: Double = 85.05112878
    static let tileBase = "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile"
    static let attribution = "Tiles © Esri — Source: Esri, Vantor, Earthstar Geographics, and the GIS User Community"
    static let sourceLabel = "Esri World Imagery"

    static func clampLat(_ lat: Double) -> Double {
        min(maxLat, max(-maxLat, lat))
    }

    static func clampZoom(_ zoom: Double) -> Double {
        guard zoom.isFinite else { return minZoom }
        return min(maxZoom, max(minZoom, zoom))
    }

    static func worldSize(_ zoom: Double) -> Double {
        tileSize * pow(2, zoom)
    }

    static func lonToWorldX(_ lon: Double, _ zoom: Double) -> Double {
        (lon + 180) / 360 * worldSize(zoom)
    }

    static func latToWorldY(_ lat: Double, _ zoom: Double) -> Double {
        let rad = clampLat(lat) * Double.pi / 180
        return (1 - log(tan(rad) + 1 / cos(rad)) / Double.pi) / 2 * worldSize(zoom)
    }

    static func unproject(_ x: Double, _ y: Double, _ zoom: Double) -> (lat: Double, lon: Double) {
        let size = worldSize(zoom)
        var lon = x / size * 360 - 180
        lon = ((lon + 180).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) - 180
        let n = Double.pi - 2 * Double.pi * y / size
        let lat = 180 / Double.pi * atan(sinh(n))
        return (clampLat(lat), lon)
    }

    /// lat/lon → 视口内屏幕坐标（点）。
    static func screenPoint(lat: Double, lon: Double, view: SatView, width: Double, height: Double) -> CGPoint {
        let cx = lonToWorldX(view.lon, view.zoom)
        let cy = latToWorldY(view.lat, view.zoom)
        return CGPoint(
            x: lonToWorldX(lon, view.zoom) - cx + width / 2,
            y: latToWorldY(lat, view.zoom) - cy + height / 2
        )
    }

    /// 覆盖视口所需的瓦片及其屏幕左上角像素（列水平环绕，行越界跳过）。
    static func tiles(for view: SatView, width: Double, height: Double) -> [SatTile] {
        guard width > 0, height > 0 else { return [] }
        let zc = clampZoom(view.zoom)
        let z = Int(zc.rounded())
        let n = Int(pow(2.0, Double(z)))
        let tileW = tileSize * pow(2, zc - Double(z))
        let left = lonToWorldX(view.lon, zc) - width / 2
        let top = latToWorldY(view.lat, zc) - height / 2
        let tx0 = Int(floor(left / tileW))
        let tx1 = Int(floor((left + width - 1) / tileW))
        let ty0 = max(0, Int(floor(top / tileW)))
        let ty1 = min(n - 1, Int(floor((top + height - 1) / tileW)))
        guard ty0 <= ty1, tx0 <= tx1 else { return [] }
        var out: [SatTile] = []
        for ty in ty0...ty1 {
            for tx in tx0...tx1 {
                let x = ((tx % n) + n) % n
                let l = Double(tx) * tileW - left
                let t = Double(ty) * tileW - top
                let url = "\(tileBase)/\(z)/\(ty)/\(x)"
                out.append(SatTile(z: z, x: x, y: ty, key: "\(z)/\(x)/\(ty)", url: url, left: l, top: t, size: tileW))
            }
        }
        return out
    }

    /// 让全部点落入内边距框内，向 3 位小数向下取整（向下取整可保证点不越出内边距）。
    static func fitBounds(_ points: [(lat: Double, lon: Double)], width: Double, height: Double, padX: Double = 56, padY: Double = 56) -> SatView {
        guard !points.isEmpty else { return SatView(lat: 0, lon: 0, zoom: minZoom) }
        var minLat = Double.infinity
        var maxLatV = -Double.infinity
        var minLon = Double.infinity
        var maxLonV = -Double.infinity
        for p in points {
            let lat = clampLat(p.lat)
            minLat = min(minLat, lat)
            maxLatV = max(maxLatV, lat)
            minLon = min(minLon, p.lon)
            maxLonV = max(maxLonV, p.lon)
        }
        let availW = max(1, width - 2 * padX)
        let availH = max(1, height - 2 * padY)
        let x0 = lonToWorldX(minLon, 0)
        let x1 = lonToWorldX(maxLonV, 0)
        let y0 = latToWorldY(maxLatV, 0)
        let y1 = latToWorldY(minLat, 0)
        let spanX = max(1e-9, x1 - x0)
        let spanY = max(1e-9, y1 - y0)
        let scale = min(availW / spanX, availH / spanY)
        var zoom = log2(scale)
        zoom = clampZoom(floor(zoom * 1000 + 1e-9) / 1000)
        if x1 - x0 < 1e-9 && y1 - y0 < 1e-9 { zoom = maxZoom }
        let center = unproject((x0 + x1) / 2, (y0 + y1) / 2, 0)
        return SatView(
            lat: (center.lat * 1e6).rounded() / 1e6,
            lon: (center.lon * 1e6).rounded() / 1e6,
            zoom: zoom
        )
    }

    /// 拖动 (dx, dy) 屏幕像素：内容跟随手指，视野中心反向移动。
    static func pan(_ view: SatView, dx: Double, dy: Double) -> SatView {
        let z = clampZoom(view.zoom)
        let cx = lonToWorldX(view.lon, z) - dx
        let cy = latToWorldY(view.lat, z) - dy
        let next = unproject(cx, cy, z)
        return SatView(lat: next.lat, lon: next.lon, zoom: z)
    }

    /// 以 (anchorX, anchorY) 为锚点缩放 delta 级，锚点下的世界点保持不动。
    static func zoom(_ view: SatView, delta: Double, anchorX: Double, anchorY: Double, width: Double, height: Double) -> SatView {
        let z0 = clampZoom(view.zoom)
        let z1 = clampZoom(z0 + delta)
        if z1 == z0 { return SatView(lat: view.lat, lon: view.lon, zoom: z0) }
        let s0 = worldSize(z0)
        let s1 = worldSize(z1)
        let nx = (lonToWorldX(view.lon, z0) + anchorX - width / 2) / s0
        let ny = (latToWorldY(view.lat, z0) + anchorY - height / 2) / s0
        let next = unproject(nx * s1 - anchorX + width / 2, ny * s1 - anchorY + height / 2, z1)
        return SatView(lat: next.lat, lon: next.lon, zoom: z1)
    }

    /// 双指捏合：中点位移做平移，再以新中点按距离比缩放。
    static func pinch(_ view: SatView, prevA: CGPoint, prevB: CGPoint, nextA: CGPoint, nextB: CGPoint, width: Double, height: Double) -> SatView {
        let prevMidX = Double(prevA.x + prevB.x) / 2
        let prevMidY = Double(prevA.y + prevB.y) / 2
        let nextMidX = Double(nextA.x + nextB.x) / 2
        let nextMidY = Double(nextA.y + nextB.y) / 2
        let prevDist = hypot(Double(prevA.x - prevB.x), Double(prevA.y - prevB.y))
        let nextDist = hypot(Double(nextA.x - nextB.x), Double(nextA.y - nextB.y))
        guard prevDist > 0, nextDist > 0 else { return SatView(lat: view.lat, lon: view.lon, zoom: clampZoom(view.zoom)) }
        let panned = pan(view, dx: nextMidX - prevMidX, dy: nextMidY - prevMidY)
        return zoom(panned, delta: log2(nextDist / prevDist), anchorX: nextMidX, anchorY: nextMidY, width: width, height: height)
    }

    /// 5 → "z5.0"；5.1 → "z5.1"；5.12 → "z5.12"。
    static func zoomLabel(_ zoom: Double) -> String {
        let z = clampZoom(zoom)
        if z == z.rounded() {
            return "z" + String(format: "%.1f", z)
        }
        var s = String(format: "%.2f", z)
        if s.hasSuffix("0") { s.removeLast() }
        return "z" + s
    }
}
