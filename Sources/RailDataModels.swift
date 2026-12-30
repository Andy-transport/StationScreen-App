import Foundation
import SwiftUI

// MARK: - 全国铁路运行图离线包（/site/rail_data.js）模型与计算
// 对照网页端 app.js 的 railTimeDomain / railGeometry / railTrainState / railStationAtNow /
// displayTrainNo / railDisplayTrains / railClockLabel / railAxisClock，口径保持一致。

struct RailMeta: Decodable {
    struct Counts: Decodable {
        let lines: Int?
        let high: Int?
        let normal: Int?
        let mixed: Int?
        let drawableLines: Int?
        let noStopLines: Int?
        let trains: Int?
        let lineTrainRows: Int?
        let lineStopRows: Int?
        let defaultLine: String?
    }

    let schema: String?
    let builtAt: String?
    let source: String?
    let sourceUrl: String?
    let sourceOfficial: Bool?
    let dataVersion: String?
    let dataGeneratedAt: String?
    let note: String?
    let classification: String?
    let canonicalRule: String?
    let kmRule: String?
    let timeRule: String?
    let defaultLine: String?
    let counts: Counts?
    let typeLabels: [String: String]?
}

/// `RAIL_LINES[i].trains[j]`：`[rawTrainNo, flat]`，flat 每 3 个一组 `[stationIdx, arrMin, depMin]`。
struct RailRawTrainPair: Decodable {
    let raw: String
    let flat: [Int]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let name = try container.decode(String.self)
        let data = try container.decode([Int].self)
        self.raw = name
        self.flat = data
    }
}

struct RailDomain: Equatable {
    let min: Double
    let max: Double
    let start: Double
    let end: Double
    var span: Double { end - start }

    /// 与网页端 railTimeDomain 一致：扫描原表每条车次 flat 数组中下标 1 之后的全部数值。
    static func make(rawTrains: [RailRawTrainPair]) -> RailDomain {
        var mn = Double.infinity
        var mx = -Double.infinity
        for pair in rawTrains {
            let flat = pair.flat
            if flat.count < 2 { continue }
            var i = 1
            while i < flat.count {
                let v = Double(flat[i])
                if v < mn { mn = v }
                if v > mx { mx = v }
                i += 1
            }
        }
        if !mn.isFinite || !mx.isFinite {
            mn = 0
            mx = 1440
        }
        let start = Swift.max(0, floor((mn - 20) / 60) * 60)
        let end = Swift.max(start + 180, ceil((mx + 20) / 60) * 60)
        return RailDomain(min: mn, max: mx, start: start, end: end)
    }
}

/// 合并时刻变体后的显示车次（同一显示车次只保留一行）。
struct RailTrain: Identifiable, Equatable {
    let code: String
    let rawNo: String
    let flat: [Int]
    var id: String { code }

    var firstTime: Int { flat.count >= 2 ? flat[1] : 0 }
    var lastTime: Int { flat.count >= 2 ? flat[flat.count - 1] : 0 }
    var firstStationIdx: Int { flat.count >= 3 ? flat[0] : 0 }
    var lastStationIdx: Int { flat.count >= 3 ? flat[flat.count - 3] : (flat.first ?? 0) }
    var stopCount: Int { flat.count / 3 }
}

struct RailLine: Identifiable {
    let name: String
    let type: String
    let km: Int
    let stationCount: Int
    let allStationCount: Int
    /// 可绘原始车次行数（含时刻变体；不是合并后的显示数）。
    let trainCount: Int
    let refCount: Int
    let stations: [String]
    /// 显示层：按 displayTrainNo 去重后的车次（优先保留原表无后缀那行）。
    let displayTrains: [RailTrain]
    /// 按原表全部车次行计算的时间域（每线独立）。
    let domain: RailDomain

    var id: String { name }
    var isDrawable: Bool { trainCount > 0 && stations.count >= 2 && !displayTrains.isEmpty }
    var displayTrainCount: Int { displayTrains.count }
}

struct RailCounts {
    let lines: Int
    let high: Int
    let normal: Int
    let mixed: Int
    let drawable: Int
    let noStop: Int
}

struct RailDataset: @unchecked Sendable {
    let meta: RailMeta
    let typeLabels: [String: String]
    let lines: [RailLine]
    let defaultLine: String
    let lineIndexByName: [String: Int]

    func typeLabel(_ type: String) -> String {
        if let v = typeLabels[type], !v.isEmpty { return v }
        switch type {
        case "high": return "高速"
        case "normal": return "普速"
        case "mixed": return "普高共线"
        default: return type
        }
    }

    var counts: RailCounts {
        var high = 0
        var normal = 0
        var mixed = 0
        var drawable = 0
        var noStop = 0
        for line in lines {
            switch line.type {
            case "high": high += 1
            case "normal": normal += 1
            case "mixed": mixed += 1
            default: break
            }
            if line.isDrawable {
                drawable += 1
            } else {
                noStop += 1
            }
        }
        return RailCounts(lines: lines.count, high: high, normal: normal, mixed: mixed, drawable: drawable, noStop: noStop)
    }
}

struct RailStop: Identifiable {
    let idx: Int
    let station: String
    let arr: Int
    let dep: Int
    var id: Int { idx }
}

/// 运行状态（本地按时刻表推算，非实时）。
struct RailServiceState {
    enum Kind { case waiting, stopped, running, arrived }
    let kind: Kind
    let label: String
    let tone: String

    var color: Color {
        switch tone {
        case "green": return Theme.green
        case "cyan": return Theme.cyan
        case "blue": return Theme.blue
        case "orange": return Theme.orange
        default: return Theme.gray
        }
    }
}

enum RailCalc {
    /// 去掉车次末尾表示内部时刻变体的单个大写字母（如 G1001B → G1001）。
    static func displayTrainNo(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let chars = Array(s)
        guard chars.count >= 2 else { return s }
        let last = chars[chars.count - 1]
        let prev = chars[chars.count - 2]
        if last.isASCII, last.isUppercase, last.isLetter, prev.isASCII, prev.isNumber {
            return String(chars.dropLast())
        }
        return s
    }

    /// 网页端 railClockLabel：分钟 → "HH:mm"，跨零点（≥1440）标「次日」。
    static func clockLabel(_ m: Double) -> String {
        let total = Int(m.rounded())
        let day = Int(floor(Double(total) / 1440.0))
        var v = total % 1440
        if v < 0 { v += 1440 }
        let hm = String(format: "%02d:%02d", v / 60, v % 60)
        return day > 0 ? "次日 \(hm)" : hm
    }

    /// 网页端 railAxisClock：连续小时（24:00、25:00 … 表示跨零点次日）。
    static func axisClock(_ m: Double) -> String {
        let total = Int(m.rounded())
        var mm = total % 60
        if mm < 0 { mm += 60 }
        let h = Int(floor(Double(total) / 60.0))
        return String(format: "%02d:%02d", h, mm)
    }

    static func stops(for train: RailTrain, in line: RailLine) -> [RailStop] {
        var out: [RailStop] = []
        let flat = train.flat
        var i = 0
        while i + 2 < flat.count {
            let si = flat[i]
            let name = (si >= 0 && si < line.stations.count) ? line.stations[si] : "—"
            out.append(RailStop(idx: si, station: name, arr: flat[i + 1], dep: flat[i + 2]))
            i += 3
        }
        return out
    }

    /// 末站序号 >= 首站序号 → 下行，否则上行（与网页端一致）。
    static func direction(for train: RailTrain) -> String {
        let flat = train.flat
        guard flat.count >= 3 else { return "上行" }
        let firstSi = flat[0]
        let lastSi = flat[flat.count - 3]
        return lastSi >= firstSi ? "下行" : "上行"
    }

    /// 网页端 railTrainState。
    static func trainState(stops: [RailStop], nowMin: Double, delay: Int) -> RailServiceState {
        guard let first = stops.first, let last = stops.last else {
            return RailServiceState(kind: .arrived, label: "已到达", tone: "gray")
        }
        let firstT = Double(first.dep + delay)
        let lastT = Double(last.arr + delay)
        if nowMin < firstT - 30 {
            return RailServiceState(kind: .waiting, label: "待发", tone: "blue")
        }
        if nowMin < firstT {
            return RailServiceState(kind: .waiting, label: "候车", tone: "blue")
        }
        if nowMin >= lastT {
            return RailServiceState(kind: .arrived, label: "已到达", tone: "gray")
        }
        for stop in stops {
            let a = Double(stop.arr + delay)
            let d = Double(stop.dep + delay)
            if nowMin >= a && nowMin < d {
                return RailServiceState(kind: .stopped, label: "停站中", tone: "cyan")
            }
        }
        return RailServiceState(kind: .running, label: "在途", tone: "green")
    }

    /// 网页端 railStationAtNow：当前时刻所在位置（站序下标，可为小数 = 相邻站间线性插值）。
    static func stationAtNow(flat: [Int], nowMin: Double, delay: Int) -> Double? {
        var ptsSi: [Double] = []
        var ptsT: [Double] = []
        var i = 0
        while i + 2 < flat.count {
            let si = flat[i]
            let a = flat[i + 1]
            let dp = flat[i + 2]
            ptsSi.append(Double(si))
            ptsT.append(Double(a + delay))
            if dp != a {
                ptsSi.append(Double(si))
                ptsT.append(Double(dp + delay))
            }
            i += 3
        }
        guard ptsT.count >= 2 else { return nil }
        guard let firstT = ptsT.first, let lastT = ptsT.last else { return nil }
        if nowMin < firstT || nowMin > lastT { return nil }
        var k = 0
        while k < ptsT.count - 1 {
            let pt = ptsT[k]
            let qt = ptsT[k + 1]
            if nowMin < pt || nowMin > qt {
                k += 1
                continue
            }
            if qt == pt { return ptsSi[k] }
            let t = (nowMin - pt) / (qt - pt)
            return ptsSi[k] + (ptsSi[k + 1] - ptsSi[k]) * t
        }
        return ptsSi[ptsSi.count - 1]
    }

    static func distanceToSegment(_ px: Double, _ py: Double, _ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) -> Double {
        let vx = bx - ax
        let vy = by - ay
        let wx = px - ax
        let wy = py - ay
        let len2 = vx * vx + vy * vy
        if len2 <= 0.000001 { return hypot(wx, wy) }
        let t = max(0, min(1, (wx * vx + wy * vy) / len2))
        return hypot(px - (ax + vx * t), py - (ay + vy * t))
    }
}

// MARK: - 运行图坐标系（对照网页端 railGeometry）

struct RailGeometry {
    let W: Double
    let H: Double
    let n: Int
    let narrow: Bool
    let zoom: Double
    let domStart: Double
    let domEnd: Double
    let sx0: Double
    let sx1: Double
    let t0: Double
    let t1: Double
    let padL: Double
    let padR: Double
    let padT: Double
    let padB: Double

    var plotW: Double { W - padL - padR }
    var plotH: Double { H - padT - padB }
    var plotBottom: Double { padT + plotH }
    var centerCx: Double { (sx0 + sx1) / 2 }
    var centerCy: Double { (t0 + t1) / 2 }

    func xAt(_ si: Double) -> Double {
        padL + (si - sx0) / (sx1 - sx0) * plotW
    }

    func yAt(_ m: Double) -> Double {
        padT + (m - t0) / (t1 - t0) * plotH
    }

    /// 点击命中：先查当前时刻线上的在途圆点，再查运行线（设计坐标 8px 以内最近者）。
    func hitTest(point: CGPoint, contentWidth: CGFloat, line: RailLine, delays: [String: Int], nowMin: Double) -> String? {
        let s = max(Double(contentWidth) / W, 0.0001)
        let px = Double(point.x) / s
        let py = Double(point.y) / s

        if nowMin >= t0 && nowMin <= t1 {
            let yNow = yAt(nowMin)
            var bestDot: (String, Double)? = nil
            for train in line.displayTrains {
                let delay = delays[train.code] ?? 0
                guard let si = RailCalc.stationAtNow(flat: train.flat, nowMin: nowMin, delay: delay) else { continue }
                let x = xAt(si)
                if x < padL - 8 || x > padL + plotW + 8 { continue }
                let dist = hypot(px - x, py - yNow)
                if dist <= 12 && (bestDot == nil || dist < bestDot!.1) {
                    bestDot = (train.code, dist)
                }
            }
            if let hit = bestDot { return hit.0 }
        }

        var best: (String, Double)? = nil
        for train in line.displayTrains {
            let delay = delays[train.code] ?? 0
            let tFirst = Double(train.firstTime + delay)
            let tLast = Double(train.lastTime + delay)
            if tLast < t0 || tFirst > t1 { continue }
            let flat = train.flat
            var prevX = 0.0
            var prevY = 0.0
            var hasPrev = false
            var i = 0
            while i + 2 < flat.count {
                let x = xAt(Double(flat[i]))
                let ya = yAt(Double(flat[i + 1] + delay))
                if hasPrev {
                    let d = RailCalc.distanceToSegment(px, py, prevX, prevY, x, ya)
                    if d <= 8 && (best == nil || d < best!.1) { best = (train.code, d) }
                }
                prevX = x
                prevY = ya
                hasPrev = true
                let a = flat[i + 1]
                let dp = flat[i + 2]
                if dp != a {
                    let yd = yAt(Double(dp + delay))
                    let d = RailCalc.distanceToSegment(px, py, prevX, prevY, x, yd)
                    if d <= 8 && (best == nil || d < best!.1) { best = (train.code, d) }
                    prevX = x
                    prevY = yd
                }
                i += 3
            }
        }
        return best?.0
    }
}

enum RailGeometryCalc {
    static func dimensions(narrow: Bool) -> (W: Double, H: Double, padL: Double, padR: Double, padT: Double, padB: Double) {
        if narrow {
            return (W: 430, H: 620, padL: 10, padR: 48, padT: 20, padB: 52)
        }
        return (W: 1120, H: 566, padL: 26, padR: 64, padT: 20, padB: 46)
    }

    static func make(n: Int, domain: RailDomain, zoomRaw: Double, follow: Bool, cxInput: Double?, cyInput: Double?, nowMin: Double, narrow: Bool) -> RailGeometry {
        let d = dimensions(narrow: narrow)
        let zoom = max(1, min(12, zoomRaw))
        let count = max(n, 2)
        let spanS = Double(count - 1) / zoom
        let spanT = domain.span / zoom
        var cx = cxInput ?? Double(count - 1) / 2
        var cy = cyInput ?? (domain.start + domain.end) / 2
        if zoom <= 1.0001 {
            cx = Double(count - 1) / 2
            cy = (domain.start + domain.end) / 2
        } else {
            if follow { cy = nowMin }
            let minCx = spanS / 2
            let maxCx = Double(count - 1) - spanS / 2
            cx = max(minCx, min(max(maxCx, minCx), cx))
            let minCy = domain.start + spanT / 2
            let maxCy = domain.end - spanT / 2
            cy = max(minCy, min(max(maxCy, minCy), cy))
        }
        return RailGeometry(
            W: d.W, H: d.H, n: count, narrow: narrow, zoom: zoom,
            domStart: domain.start, domEnd: domain.end,
            sx0: cx - spanS / 2, sx1: cx + spanS / 2,
            t0: cy - spanT / 2, t1: cy + spanT / 2,
            padL: d.padL, padR: d.padR, padT: d.padT, padB: d.padB
        )
    }
}

// MARK: - 离线包解析（ES Module 文本 → 严格 JSON）

enum RailDataError: LocalizedError {
    case missingSection(String)
    case invalidJSON(String)
    case badResponse
    case http(Int)
    case encoding
    case emptyPayload

    var errorDescription: String? {
        switch self {
        case .missingSection(let name): return "离线包缺少 \(name) 导出"
        case .invalidJSON(let name): return "离线包 \(name) 解析失败"
        case .badResponse: return "服务器响应无效"
        case .http(let code): return "服务器返回 HTTP \(code)"
        case .encoding: return "离线包不是 UTF-8 文本"
        case .emptyPayload: return "离线包内容为空"
        }
    }
}

enum RailDataParser {
    static let metaMarker = "export const RAIL_META = "
    static let typeLabelsMarker = "export const RAIL_TYPE_LABELS = "
    static let linesMarker = "export const RAIL_LINES = "
    static let defaultLineMarker = "export const RAIL_DEFAULT_LINE = "
    private static let nextExport = "\nexport const "

    static func parse(_ text: String) throws -> RailDataset {
        guard let metaStr = slice(text, marker: metaMarker) else { throw RailDataError.missingSection("RAIL_META") }
        guard let labelsStr = slice(text, marker: typeLabelsMarker) else { throw RailDataError.missingSection("RAIL_TYPE_LABELS") }
        guard let linesStr = slice(text, marker: linesMarker) else { throw RailDataError.missingSection("RAIL_LINES") }

        let decoder = JSONDecoder()
        let meta: RailMeta
        do {
            meta = try decoder.decode(RailMeta.self, from: Data(metaStr.utf8))
        } catch {
            throw RailDataError.invalidJSON("RAIL_META")
        }
        let labels: [String: String]
        if let parsed = try? decoder.decode([String: String].self, from: Data(labelsStr.utf8)) {
            labels = parsed
        } else {
            throw RailDataError.invalidJSON("RAIL_TYPE_LABELS")
        }
        let rawLines: [RawLine]
        do {
            rawLines = try decoder.decode([RawLine].self, from: Data(linesStr.utf8))
        } catch {
            throw RailDataError.invalidJSON("RAIL_LINES")
        }

        var defaultLine = meta.defaultLine ?? ""
        if let defStr = slice(text, marker: defaultLineMarker),
           let parsed = try? decoder.decode(String.self, from: Data(defStr.utf8)),
           !parsed.isEmpty {
            defaultLine = parsed
        }

        var lines: [RailLine] = []
        lines.reserveCapacity(rawLines.count)
        var indexByName: [String: Int] = [:]
        indexByName.reserveCapacity(rawLines.count)
        for raw in rawLines {
            let line = buildLine(raw)
            indexByName[line.name] = lines.count
            lines.append(line)
        }
        if defaultLine.isEmpty || indexByName[defaultLine] == nil {
            defaultLine = lines.first(where: { $0.isDrawable })?.name ?? lines.first?.name ?? "京沪高速线"
        }
        let mergedLabels = labels.isEmpty ? (meta.typeLabels ?? [:]) : labels
        return RailDataset(meta: meta, typeLabels: mergedLabels, lines: lines, defaultLine: defaultLine, lineIndexByName: indexByName)
    }

    /// 取 `export const X = <JSON>;` 的 JSON 部分：从 marker 末尾到下一个顶层 `export const`，去掉尾部空白与分号。
    private static func slice(_ text: String, marker: String) -> String? {
        guard let startRange = text.range(of: marker) else { return nil }
        let afterStart = startRange.upperBound
        var endIndex = text.endIndex
        if let nextRange = text.range(of: nextExport, range: afterStart..<text.endIndex) {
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

    private static func buildLine(_ raw: RawLine) -> RailLine {
        let domain = RailDomain.make(rawTrains: raw.trains)
        var order: [String] = []
        var picked: [String: (raw: String, flat: [Int])] = [:]
        order.reserveCapacity(raw.trains.count)
        for pair in raw.trains {
            let code = RailCalc.displayTrainNo(pair.raw)
            if code.isEmpty { continue }
            if let prev = picked[code] {
                if pair.raw == code && prev.raw != code {
                    picked[code] = (pair.raw, pair.flat)
                }
            } else {
                order.append(code)
                picked[code] = (pair.raw, pair.flat)
            }
        }
        var trains: [RailTrain] = []
        trains.reserveCapacity(order.count)
        for code in order {
            guard let p = picked[code] else { continue }
            trains.append(RailTrain(code: code, rawNo: p.raw, flat: p.flat))
        }
        return RailLine(
            name: raw.name, type: raw.type, km: raw.km,
            stationCount: raw.stationCount, allStationCount: raw.allStationCount,
            trainCount: raw.trainCount, refCount: raw.refCount,
            stations: raw.stations, displayTrains: trains, domain: domain
        )
    }

    private struct RawLine: Decodable {
        let name: String
        let type: String
        let km: Int
        let stationCount: Int
        let allStationCount: Int
        let trainCount: Int
        let refCount: Int
        let stations: [String]
        let trains: [RailRawTrainPair]

        enum CodingKeys: String, CodingKey {
            case name, type, km, stationCount, allStationCount, trainCount, refCount, stations, trains
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            type = (try? c.decode(String.self, forKey: .type)) ?? ""
            km = (try? c.decode(Int.self, forKey: .km)) ?? 0
            stationCount = (try? c.decode(Int.self, forKey: .stationCount)) ?? 0
            allStationCount = (try? c.decode(Int.self, forKey: .allStationCount)) ?? 0
            trainCount = (try? c.decode(Int.self, forKey: .trainCount)) ?? 0
            refCount = (try? c.decode(Int.self, forKey: .refCount)) ?? 0
            stations = (try? c.decode([String].self, forKey: .stations)) ?? []
            trains = (try? c.decode([RailRawTrainPair].self, forKey: .trains)) ?? []
        }
    }
}
