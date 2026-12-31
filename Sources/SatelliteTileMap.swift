import SwiftUI
import UIKit

// MARK: - 04 列车位置 · 卫星底图（纯原生瓦片地图，对照网页端 satelliteMapHTML / satelliteOverlaySVG）
// 卫星影像瓦片来自公开的 Esri World Imagery（HTTPS，ATS 默认放行，无需定位权限）；
// 线路、站点与列车标记只是本地推演叠加层：站点经纬度为近似演示坐标，连线为站点间直线示意，
// 不代表实际铁路走向，列车标记也不是真实列车定位。
// 显式保留 Esri 版权署名：SatMapMath.attribution（与网页端 SATELLITE_ATTRIBUTION 一致）。

enum TileLoadStatus: Equatable {
    case loading, ready, partial, failed
}

/// 轻量内存瓦片缓存 + 下载器（复用已加载瓦片；失败瓦片可在拖拽 / 缩放后重试）。
final class TileLoader: ObservableObject {
    enum TileState {
        case idle, loading, loaded, failed
    }

    @Published private(set) var revision: Int = 0
    /// 每次重试失败瓦片时自增，用于重新触发瓦片请求任务。
    @Published private(set) var retryNonce: Int = 0

    private let cache = NSCache<NSString, UIImage>()
    private var states: [String: TileState] = [:]
    private var inFlight: Set<String> = []
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 20
        config.httpAdditionalHeaders = ["User-Agent": "StationScreen/1.0.4 (iOS)"]
        session = URLSession(configuration: config)
        cache.countLimit = 256
        cache.totalCostLimit = 80 * 1024 * 1024
    }

    func image(for key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func state(for key: String) -> TileState {
        if cache.object(forKey: key as NSString) != nil { return .loaded }
        return states[key] ?? .idle
    }

    func request(_ tile: SatTile) {
        let key = tile.key
        if cache.object(forKey: key as NSString) != nil { return }
        if inFlight.contains(key) { return }
        if states[key] == .loading || states[key] == .loaded { return }
        guard let url = URL(string: tile.url) else {
            states[key] = .failed
            revision &+= 1
            return
        }
        inFlight.insert(key)
        states[key] = .loading
        session.dataTask(with: url) { [weak self] data, response, _ in
            let image: UIImage? = {
                guard let data, let img = UIImage(data: data), img.size.width > 0 else { return nil }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) { return nil }
                return img
            }()
            let byteCount = data?.count ?? 0
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight.remove(key)
                if let image {
                    self.cache.setObject(image, forKey: key as NSString, cost: byteCount)
                    self.states[key] = .loaded
                } else {
                    self.states[key] = .failed
                }
                self.revision &+= 1
            }
        }.resume()
    }

    /// 清掉失败记录，让下一次请求重新加载（网页端 dropFailedTiles）。
    func retryFailed() {
        var changed = false
        for (key, value) in states where value == .failed {
            states.removeValue(forKey: key)
            changed = true
        }
        if changed {
            retryNonce &+= 1
            revision &+= 1
        }
    }
}

/// 卫星瓦片层（观察 TileLoader，仅在瓦片变化时重绘）。
struct SatelliteTilesLayer: View {
    @ObservedObject var loader: TileLoader
    let tiles: [SatTile]

    var body: some View {
        Canvas { context, _ in
            for tile in tiles {
                if let image = loader.image(for: tile.key) {
                    context.draw(
                        Image(uiImage: image),
                        in: CGRect(x: tile.left, y: tile.top, width: tile.size, height: tile.size)
                    )
                }
            }
        }
    }
}

/// 叠加层布局：站点牌与列车 pill 的贪心避让，绕过底图 chrome（读数 / 缩放按钮 / 署名 / 状态）。
struct SatelliteOverlayLayout {
    struct StationPlate: Identifiable {
        let id: Int
        let point: CGPoint
        let name: String
        let plate: CGRect
    }

    struct Marker: Identifiable {
        let id: String
        let train: DemoTrain
        let point: CGPoint
        let dy: Double
        let color: Color
        let isSelected: Bool
        let pillW: Double
        let pill: CGRect
    }

    let route: DemoRoute
    let width: Double
    let height: Double
    let points: [CGPoint]
    let stations: [StationPlate]
    let markers: [Marker]

    init(route: DemoRoute, delays: [String: Int], selectedID: String?, nowMin: Double, view: SatView, width: Double, height: Double, chrome: [CGRect]) {
        self.route = route
        self.width = width
        self.height = height
        let pts = route.stations.map { st in
            SatMapMath.screenPoint(lat: st.lat, lon: st.lon, view: view, width: width, height: height)
        }
        self.points = pts

        func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
            a.minX < b.maxX + 4 && a.maxX + 4 > b.minX && a.minY < b.maxY + 4 && a.maxY + 4 > b.minY
        }

        func freeSpot(anchorX: Double, anchorY: Double, w: Double, h: Double, occupied: [CGRect]) -> CGRect? {
            let maxX = width - w - 4
            let maxY = height - h - 4
            guard maxX >= 4, maxY >= 4 else { return nil }
            var best: CGRect? = nil
            var bestD = Double.infinity
            var gy = 4.0
            while gy <= maxY {
                var gx = 4.0
                while gx <= maxX {
                    let r = CGRect(x: gx, y: gy, width: w, height: h)
                    if !occupied.contains(where: { overlaps(r, $0) }) {
                        let d = hypot(gx + w / 2 - anchorX, gy + h / 2 - anchorY)
                        if d < bestD {
                            bestD = d
                            best = r
                        }
                    }
                    gx += 6
                }
                gy += 6
            }
            return best
        }

        // 预留 chrome 区域
        var reserved: [CGRect] = chrome.map { rect in
            CGRect(x: rect.minX - 2, y: rect.minY - 2, width: rect.width + 4, height: rect.height + 4)
        }

        // 站点圆点 + 站名牌（同一点的重复站名，如环线终点，跳过）
        var plates: [StationPlate] = []
        for i in route.stations.indices {
            guard i < pts.count else { continue }
            let p = pts[i]
            if i > 0 {
                var duplicated = false
                for j in 0..<i where j < pts.count {
                    if abs(pts[j].x - p.x) < 1 && abs(pts[j].y - p.y) < 1 {
                        duplicated = true
                        break
                    }
                }
                if duplicated { continue }
            }
            let st = route.stations[i]
            let plateW = Double(st.name.count) * 12 + 14
            let plateH = 20.0
            let px = Double(p.x)
            let py = Double(p.y)
            let candidates: [(Double, Double)] = [
                (px - plateW / 2, py + 24), (px - plateW / 2, py - 24 - plateH),
                (px + 22, py - plateH / 2), (px - 22 - plateW, py - plateH / 2),
                (px - plateW / 2, py - 50 - plateH), (px - plateW / 2, py + 50),
                (px + 22, py + 24), (px - 22 - plateW, py + 24),
                (px + 22, py - 24 - plateH), (px - 22 - plateW, py - 24 - plateH),
                (px - plateW / 2, py - 78 - plateH), (px - plateW / 2, py + 78),
                (px + 44, py - plateH / 2), (px - 44 - plateW, py - plateH / 2)
            ]
            var placed: CGRect? = nil
            for (x, y) in candidates {
                let cx = max(4, min(width - plateW - 4, x))
                let cy = max(4, min(height - plateH - 4, y))
                let rect = CGRect(x: cx, y: cy, width: plateW, height: plateH)
                if !reserved.contains(where: { overlaps(rect, $0) }) {
                    placed = rect
                    break
                }
            }
            if placed == nil {
                placed = freeSpot(anchorX: px, anchorY: py + 24, w: plateW, h: plateH, occupied: reserved)
            }
            if placed == nil {
                let cx = max(4, min(width - plateW - 4, px - plateW / 2))
                let cy = max(4, min(height - plateH - 4, py + 24))
                placed = CGRect(x: cx, y: cy, width: plateW, height: plateH)
            }
            if let placed {
                reserved.append(placed)
                plates.append(StationPlate(id: i, point: p, name: st.name, plate: placed))
            }
        }
        self.stations = plates

        // 列车标记
        struct RawMarker {
            var train: DemoTrain
            var info: DemoPositionInfo
            var point: CGPoint
            var dy: Double
            var color: Color
            var isSelected: Bool
            var pillW: Double
            var pill: CGRect
        }
        var raw: [RawMarker] = []
        for train in route.trains {
            let delay = delays[train.id] ?? 0
            guard let info = DemoEngine.positionInfo(train, route: route, nowMin: nowMin, delay: delay) else { continue }
            guard !pts.isEmpty else { continue }
            var p = pts[min(info.idx, pts.count - 1)]
            if info.phase == "running" {
                let a = pts[min(info.from, pts.count - 1)]
                let b = pts[min(info.to, pts.count - 1)]
                p = CGPoint(
                    x: a.x + (b.x - a.x) * info.progress,
                    y: a.y + (b.y - a.y) * info.progress
                )
            }
            raw.append(RawMarker(
                train: train, info: info, point: p, dy: 0,
                color: DemoEngine.trainColor(train, delay: delay),
                isSelected: train.id == selectedID,
                pillW: Double(train.number.count) * 8.8 + 19,
                pill: .zero
            ))
        }
        // 同点停靠 / 候车的多车沿 y 错开；运行中的车保持在站间连线上
        var stacked: [RawMarker] = []
        for idx in raw.indices {
            if raw[idx].info.phase == "running" { continue }
            let p = raw[idx].point
            let same = stacked.filter { hypot($0.point.x - p.x, $0.point.y - p.y) < 6 }.count
            if same > 0 {
                let sign: Double = same % 2 == 1 ? 1 : -1
                raw[idx].dy = sign * Double((same + 1) / 2) * 24
            }
            stacked.append(raw[idx])
        }

        // 贪心避让标签：选中的车优先
        var used = reserved
        let order = raw.indices.sorted { lhs, rhs in
            let l = raw[lhs].isSelected ? 0 : 1
            let r = raw[rhs].isSelected ? 0 : 1
            if l != r { return l < r }
            return lhs < rhs
        }
        for idx in order {
            let m = raw[idx]
            let cy = Double(m.point.y) + m.dy
            let w = m.pillW
            let px = Double(m.point.x)
            let candidates: [(Double, Double)] = [
                (12, -16), (12, 10), (-w - 12, -16), (-w - 12, 10), (12, -70), (12, 40), (-w - 12, -70), (-w - 12, 40),
                (12, -100), (-w - 12, -100), (12, 70), (-w - 12, 70), (12, -130), (-w - 12, -130), (12, 100), (-w - 12, 100),
                (-w / 2, -48), (-w / 2, 34), (-w / 2, -78), (-w / 2, 64)
            ]
            var chosen: CGRect? = nil
            for (dx, dy) in candidates {
                let x = max(4, min(width - w - 4, px + dx))
                let y = max(4, min(height - 25 - 4, cy + dy))
                let rect = CGRect(x: x, y: y, width: w, height: 25)
                if !used.contains(where: { overlaps(rect, $0) }) {
                    chosen = rect
                    break
                }
            }
            if chosen == nil {
                chosen = freeSpot(anchorX: px, anchorY: cy, w: w, h: 25, occupied: used)
            }
            if chosen == nil {
                let x = max(4, min(width - w - 4, px + 12))
                let y = max(4, min(height - 25 - 4, cy + 10))
                chosen = CGRect(x: x, y: y, width: w, height: 25)
            }
            if let chosen {
                used.append(chosen)
                raw[idx].pill = chosen
            }
        }
        self.markers = raw.map { m in
            Marker(id: m.train.id, train: m.train, point: m.point, dy: m.dy, color: m.color, isSelected: m.isSelected, pillW: m.pillW, pill: m.pill)
        }
    }

    func hitMarker(at point: CGPoint) -> String? {
        for m in markers where m.pill.insetBy(dx: -4, dy: -4).contains(point) {
            return m.id
        }
        var best: (id: String, dist: CGFloat)? = nil
        for m in markers {
            let c = CGPoint(x: m.point.x, y: m.point.y + m.dy)
            let d = hypot(point.x - c.x, point.y - c.y)
            if d <= 24 && (best == nil || d < best!.dist) {
                best = (m.id, d)
            }
        }
        return best?.id
    }
}

/// 卫星底图上的本地演示叠加层（线路 + 站点 + 列车标记），屏幕点坐标直接绘制。
struct SatelliteOverlayCanvas: View {
    let layout: SatelliteOverlayLayout

    var body: some View {
        Canvas { context, _ in
            let accent = Theme.gold
            let light = Color(hex: 0xF1ECE1)

            if layout.points.count >= 2 {
                var line = Path()
                line.move(to: layout.points[0])
                for pt in layout.points.dropFirst() {
                    line.addLine(to: pt)
                }
                context.stroke(line, with: .color(Color(hex: 0x04090D).opacity(0.78)), style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                context.stroke(line, with: .color(accent.opacity(0.35)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                context.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round, dash: [8, 7]))
            }

            for st in layout.stations {
                let p = st.point
                let outer = Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22))
                context.fill(outer, with: .color(Color(hex: 0x050B10).opacity(0.60)))
                context.stroke(outer, with: .color(accent.opacity(0.45)), lineWidth: 1)
                let inner = Path(ellipseIn: CGRect(x: p.x - 4.2, y: p.y - 4.2, width: 8.4, height: 8.4))
                context.fill(inner, with: .color(accent))
                context.stroke(inner, with: .color(Color(hex: 0x050B10).opacity(0.90)), lineWidth: 1.6)

                let box = Path(roundedRect: st.plate, cornerRadius: 4)
                context.fill(box, with: .color(Color(hex: 0x050B10).opacity(0.82)))
                context.stroke(box, with: .color(accent.opacity(0.30)), lineWidth: 1)
                let text = Text(st.name)
                    .font(.appSystem(size: 11.5, weight: .medium))
                    .tracking(0.5)
                    .foregroundColor(light)
                context.draw(text, at: CGPoint(x: st.plate.midX, y: st.plate.midY), anchor: .center)
            }

            let ordered = layout.markers.sorted { lhs, rhs in
                let l = lhs.isSelected ? 0 : 1
                let r = rhs.isSelected ? 0 : 1
                return l < r
            }
            for m in ordered {
                let cx = m.point.x
                let cy = m.point.y + m.dy
                let haloR: CGFloat = m.isSelected ? 22 : 16
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - haloR, y: cy - haloR, width: haloR * 2, height: haloR * 2)),
                    with: .color(m.color.opacity(m.isSelected ? 0.17 : 0.07))
                )
                let coreR: CGFloat = m.isSelected ? 8 : 6.5
                let core = Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2))
                var glow = context
                glow.addFilter(.shadow(color: m.color.opacity(0.8), radius: 5))
                glow.fill(core, with: .color(m.color))
                context.stroke(core, with: .color(Color(hex: 0x050A0E).opacity(0.90)), lineWidth: 1.5)
                context.fill(Path(ellipseIn: CGRect(x: cx - 2, y: cy - 2, width: 4, height: 4)), with: .color(Color(hex: 0x061017)))

                let box = Path(roundedRect: m.pill, cornerRadius: 4)
                context.fill(box, with: .color(Color(hex: 0x050A0F).opacity(0.90)))
                context.stroke(box, with: .color(m.color.opacity(m.isSelected ? 0.95 : 0.55)), lineWidth: 1)
                let text = Text(m.train.number)
                    .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundColor(m.isSelected ? m.color : light)
                context.draw(text, at: CGPoint(x: m.pill.midX, y: m.pill.midY), anchor: .center)
            }
        }
    }
}

/// 纯原生卫星瓦片地图：拖动平移、双指捏合缩放、＋ / － / 全览按钮。
struct SatelliteMapView: View {
    let route: DemoRoute
    let delays: [String: Int]
    let selectedID: String?
    let nowMin: Double
    let mapHeight: CGFloat
    let onSelect: (String) -> Void

    @StateObject private var loader = TileLoader()
    @State private var view: SatView? = nil
    @State private var fittedKey: String = ""
    @State private var dragStart: SatView? = nil
    @State private var pinchStart: SatView? = nil

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            let key = "\(route.id)-\(Int(w.rounded()))x\(Int(h.rounded()))"
            let fit = SatMapMath.fitBounds(
                route.stations.map { (lat: $0.lat, lon: $0.lon) },
                width: Double(w), height: Double(h), padX: 72, padY: 58
            )
            let current = view ?? fit
            let tiles = SatMapMath.tiles(for: current, width: Double(w), height: Double(h))
            let status = tileStatus(tiles: tiles)
            let blocked = status == .failed
            let chrome = chromeRects(width: w, height: h, blocked: blocked)
            let overlay = SatelliteOverlayLayout(
                route: route, delays: delays, selectedID: selectedID, nowMin: nowMin,
                view: current, width: Double(w), height: Double(h), chrome: chrome
            )
            let signature = tiles.map(\.key).joined(separator: "|") + "#\(loader.retryNonce)"

            ZStack {
                Theme.panelRaised
                SatelliteTilesLayer(loader: loader, tiles: tiles)
                SatelliteOverlayCanvas(layout: overlay)
                chromeLayer(current: current, fit: fit, size: CGSize(width: w, height: h), status: status)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(dragGesture(fit: fit, w: w, h: h))
            .simultaneousGesture(
                SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                    if let id = overlay.hitMarker(at: value.location) {
                        onSelect(id)
                    }
                }
            )
            .simultaneousGesture(pinchGesture(fit: fit, w: w, h: h))
            .onChange(of: signature, initial: true) { _, _ in
                for tile in tiles {
                    loader.request(tile)
                }
            }
            .onAppear {
                if view == nil || fittedKey != key {
                    view = fit
                    fittedKey = key
                }
            }
            .onChange(of: key) { _, newKey in
                view = fit
                fittedKey = newKey
            }
        }
        .frame(height: mapHeight)
    }

    // MARK: 状态

    private func tileStatus(tiles: [SatTile]) -> TileLoadStatus {
        guard !tiles.isEmpty else { return .loading }
        var loaded = 0
        var failed = 0
        for tile in tiles {
            switch loader.state(for: tile.key) {
            case .loaded: loaded += 1
            case .failed: failed += 1
            default: break
            }
        }
        if loaded == tiles.count { return .ready }
        if failed == tiles.count { return .failed }
        if failed > 0 { return .partial }
        return .loading
    }

    private func statusText(_ status: TileLoadStatus) -> String {
        switch status {
        case .ready: return "卫星影像已加载 · 叠加层为本地推演"
        case .partial: return "部分卫星瓦片未加载（网络受限）；演示线路与列车标记仍可使用，非真实列车定位。"
        case .loading: return "正在加载卫星影像…"
        case .failed: return ""
        }
    }

    /// 供叠加层避让的 chrome 矩形（读数、缩放按钮、底部状态 + 署名；失败时加中央提示框）。
    private func chromeRects(width: CGFloat, height: CGFloat, blocked: Bool) -> [CGRect] {
        var rects: [CGRect] = [
            CGRect(x: 8, y: 8, width: min(286, max(80, width - 104)), height: 28),
            CGRect(x: width - 54, y: 8, width: 46, height: 122),
            CGRect(x: 6, y: height - 70, width: max(10, width - 12), height: 64)
        ]
        if blocked {
            rects.append(CGRect(x: 12, y: height / 2 - 56, width: max(10, width - 24), height: 112))
        }
        return rects
    }

    // MARK: 手势

    private func dragGesture(fit: SatView, w: CGFloat, h: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if dragStart == nil {
                    dragStart = view ?? fit
                    fittedKey = "\(route.id)-\(Int(w.rounded()))x\(Int(h.rounded()))"
                }
                guard let start = dragStart else { return }
                view = SatMapMath.pan(start, dx: Double(value.translation.width), dy: Double(value.translation.height))
            }
            .onEnded { _ in
                dragStart = nil
                loader.retryFailed()
            }
    }

    private func pinchGesture(fit: SatView, w: CGFloat, h: CGFloat) -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                if pinchStart == nil {
                    pinchStart = view ?? fit
                    fittedKey = "\(route.id)-\(Int(w.rounded()))x\(Int(h.rounded()))"
                }
                guard let start = pinchStart else { return }
                let factor = Double(max(value, 0.01))
                let delta = log2(factor)
                view = SatMapMath.zoom(
                    start, delta: delta,
                    anchorX: Double(w) / 2, anchorY: Double(h) / 2,
                    width: Double(w), height: Double(h)
                )
            }
            .onEnded { _ in
                pinchStart = nil
                loader.retryFailed()
            }
    }

    // MARK: chrome 覆盖层

    @ViewBuilder
    private func chromeLayer(current: SatView, fit: SatView, size: CGSize, status: TileLoadStatus) -> some View {
        ZStack {
            readoutView(current: current)
            controlsView(current: current, fit: fit, size: size)
            bottomChromeView(status: status)
            if status == .failed {
                fallbackView
            }
        }
    }

    /// 左上：本地推演 + 底图读数。
    private func readoutView(current: SatView) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("本地推演")
                    .font(.appSystem(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.toneGold)
                Text("卫星底图 · \(SatMapMath.zoomLabel(current.zoom)) · 拖动平移 / 双指缩放")
                    .font(.appSystem(size: 10, weight: .medium))
                    .foregroundStyle(Color(hex: 0xF1ECE1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(hex: 0x050B10).opacity(0.72))
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
        .padding(.top, 8)
    }

    /// 右上：＋ / － / 全览。
    private func controlsView(current: SatView, fit: SatView, size: CGSize) -> some View {
        let w = Double(size.width)
        let h = Double(size.height)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    Button {
                        view = SatMapMath.zoom(current, delta: 1, anchorX: w / 2, anchorY: h / 2, width: w, height: h)
                        loader.retryFailed()
                    } label: {
                        chromeIcon("plus")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("放大地图")

                    Button {
                        view = SatMapMath.zoom(current, delta: -1, anchorX: w / 2, anchorY: h / 2, width: w, height: h)
                        loader.retryFailed()
                    } label: {
                        chromeIcon("minus")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("缩小地图")

                    Button {
                        view = fit
                        loader.retryFailed()
                    } label: {
                        Text("全览")
                            .font(.appSystem(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: 0xF1ECE1))
                            .frame(width: 38, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(hex: 0x050B10).opacity(0.72))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("回到线路全览")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.trailing, 8)
        .padding(.top, 8)
    }

    /// 底部：加载状态 + Esri 署名（左下）。
    private func bottomChromeView(status: TileLoadStatus) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            if status != .failed {
                Text(statusText(status))
                    .font(.appSystem(size: 9, weight: .medium))
                    .foregroundStyle(Color(hex: 0xF1ECE1).opacity(0.92))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color(hex: 0x050B10).opacity(0.66))
                    )
            }
            Text(SatMapMath.attribution)
                .font(.appSystem(size: 9, weight: .medium))
                .foregroundStyle(Color(hex: 0xF1ECE1).opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(hex: 0x050B10).opacity(0.66))
                )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    /// 全部瓦片失败：中央回退提示。
    private var fallbackView: some View {
        VStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.appSystem(size: 16, weight: .semibold))
                .foregroundStyle(Theme.toneGold)
            Text("卫星影像加载失败：当前无法获取 Esri 世界影像瓦片。演示线路与列车标记仍可使用（本地推演，非真实列车定位）；请检查网络后拖动、缩放或点「全览」重试。")
                .font(.appSystem(size: 11, weight: .medium))
                .foregroundStyle(Color(hex: 0xF1ECE1))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: 0x050B10).opacity(0.82))
        )
        .padding(.horizontal, 16)
    }

    private func chromeIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.appSystem(size: 13, weight: .bold))
            .foregroundStyle(Color(hex: 0xF1ECE1))
            .frame(width: 38, height: 32)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(hex: 0x050B10).opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
    }
}
