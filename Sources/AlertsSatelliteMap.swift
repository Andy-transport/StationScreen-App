import SwiftUI
import UIKit

// MARK: - 05 列车预警 · 卫星图（估算位置）
// 复用 04 的 Esri World Imagery 瓦片层（TileLoader / SatelliteTilesLayer，保留署名），
// 叠加全国铁路线虚拟示意、用户定位点、haversine 阈值圆（64 点球面圆）、命中列车点与估算区间连线；
// 支持拖动、双指缩放、＋ / － / 全览；逐秒只刷新覆盖层，不重置用户视图。

struct AlertsSatelliteMapView: View {
    let scene: AlertSatScene
    let networkLines: [AlertPreparedLine]
    let mapHeight: CGFloat
    let focusTrainNo: String?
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
            let fit = fitView(width: Double(w), height: Double(h))
            let current = view ?? fit
            let tiles = SatMapMath.tiles(for: current, width: Double(w), height: Double(h))
            let status = tileStatus(tiles: tiles)
            let signature = tiles.map(\.key).joined(separator: "|") + "#\(loader.retryNonce)"
            let fitKey = "\(scene.warnKm)-\(Int(w.rounded()))x\(Int(h.rounded()))"

            ZStack {
                Theme.panelRaised
                SatelliteTilesLayer(loader: loader, tiles: tiles)
                AlertsNetworkCanvas(view: current, lines: networkLines, width: Double(w), height: Double(h))
                AlertsOverlayCanvas(
                    scene: scene, view: current, width: Double(w), height: Double(h),
                    focusTrainNo: focusTrainNo
                )
                chromeLayer(current: current, fit: fit, size: CGSize(width: w, height: h), status: status)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(dragGesture(fit: fit))
            .simultaneousGesture(
                SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                    if let id = hitMarker(at: value.location, view: current, w: Double(w), h: Double(h)) {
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
                if view == nil || fittedKey != fitKey {
                    view = fit
                    fittedKey = fitKey
                }
            }
            .onChange(of: fitKey) { _, newKey in
                // 阈值变化 / 尺寸变化时重新全览；坐标逐秒更新不重置用户视图。
                fittedKey = newKey
                view = fit
            }
        }
        .frame(height: mapHeight)
    }

    private func fitView(width: Double, height: Double) -> SatView {
        let points = scene.bounds.map { (lat: $0.lat, lon: $0.lon) }
        if points.isEmpty {
            return SatView(lat: scene.origin.lat, lon: scene.origin.lon, zoom: 13)
        }
        return SatMapMath.fitBounds(points, width: width, height: height, padX: 54, padY: 62)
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
        case .ready: return "卫星影像已加载 · 叠加层为估算（非实测）"
        case .partial: return "部分卫星瓦片未加载（网络受限）；估算叠加层仍可使用。"
        case .loading: return "正在加载卫星影像…"
        case .failed: return ""
        }
    }

    // MARK: 手势

    private func dragGesture(fit: SatView) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if dragStart == nil {
                    dragStart = view ?? fit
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
                }
                guard let start = pinchStart else { return }
                let factor = Double(max(value, 0.01))
                view = SatMapMath.zoom(
                    start, delta: log2(factor),
                    anchorX: Double(w) / 2, anchorY: Double(h) / 2,
                    width: Double(w), height: Double(h)
                )
            }
            .onEnded { _ in
                pinchStart = nil
                loader.retryFailed()
            }
    }

    private func hitMarker(at point: CGPoint, view: SatView, w: Double, h: Double) -> String? {
        var best: (id: String, dist: CGFloat)? = nil
        for m in scene.markers {
            let p = SatMapMath.screenPoint(lat: m.lat, lon: m.lon, view: view, width: w, height: h)
            let pillRect = AlertsOverlayCanvas.pillRect(for: p, trainNo: m.trainNo, width: w, height: h)
            if pillRect.insetBy(dx: -4, dy: -4).contains(point) { return m.trainNo }
            let d = hypot(point.x - p.x, point.y - p.y)
            if d <= 24 && (best == nil || d < best!.dist) {
                best = (m.trainNo, d)
            }
        }
        return best?.id
    }

    // MARK: chrome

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

    private func readoutView(current: SatView) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("估算 · 非实时")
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
                    .accessibilityLabel("回到预警范围全览")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.trailing, 8)
        .padding(.top, 8)
    }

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

    private var fallbackView: some View {
        VStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.appSystem(size: 16, weight: .semibold))
                .foregroundStyle(Theme.toneGold)
            Text("卫星影像加载失败：当前无法获取 Esri 世界影像瓦片。估算列车点与阈值圆仍可使用（估算非实测）；请检查网络后拖动、缩放或点「全览」重试。")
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

// MARK: - 全国铁路线虚拟示意（Canvas）

struct AlertsNetworkCanvas: View {
    let view: SatView
    let lines: [AlertPreparedLine]
    let width: Double
    let height: Double

    var body: some View {
        Canvas { context, _ in
            guard width > 0, height > 0 else { return }
            // 视口经纬度包围盒，用于裁剪屏外线路
            let z = SatMapMath.clampZoom(view.zoom)
            let size = SatMapMath.worldSize(z)
            let leftX = SatMapMath.lonToWorldX(view.lon, z) - width / 2
            let topY = SatMapMath.latToWorldY(view.lat, z) - height / 2
            let topLeft = SatMapMath.unproject(leftX, topY, z)
            let bottomRight = SatMapMath.unproject(leftX + width, topY + height, z)
            let vMinLat = min(topLeft.lat, bottomRight.lat)
            let vMaxLat = max(topLeft.lat, bottomRight.lat)
            let vMinLon = min(topLeft.lon, bottomRight.lon)
            let vMaxLon = max(topLeft.lon, bottomRight.lon)

            for line in lines {
                guard line.hasBBox else { continue }
                if line.maxLat < vMinLat || line.minLat > vMaxLat || line.maxLon < vMinLon || line.minLon > vMaxLon { continue }
                let isHigh = line.type == "high"
                var path = Path()
                var hasPoint = false
                for run in line.networkRuns {
                    guard let first = run.first else { continue }
                    // 快速跳过与视口不相交的 run
                    var rMinLat = first.lat, rMaxLat = first.lat, rMinLon = first.lon, rMaxLon = first.lon
                    for p in run {
                        if p.lat < rMinLat { rMinLat = p.lat }
                        if p.lat > rMaxLat { rMaxLat = p.lat }
                        if p.lon < rMinLon { rMinLon = p.lon }
                        if p.lon > rMaxLon { rMaxLon = p.lon }
                    }
                    if rMaxLat < vMinLat || rMinLat > vMaxLat || rMaxLon < vMinLon || rMinLon > vMaxLon { continue }
                    for (idx, p) in run.enumerated() {
                        let pt = SatMapMath.screenPoint(lat: p.lat, lon: p.lon, view: view, width: width, height: height)
                        if idx == 0 {
                            path.move(to: pt)
                        } else {
                            path.addLine(to: pt)
                        }
                    }
                    hasPoint = true
                }
                if !hasPoint { continue }
                let color = isHigh
                    ? Color(hex: 0xF2C66D).opacity(0.40)
                    : Color(hex: 0xD9E4F2).opacity(0.22)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: isHigh ? 1.1 : 0.8, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - 预警覆盖层（用户点 / 阈值圆 / 命中点 / 估算区间连线 / 空心最近点）

struct AlertsOverlayCanvas: View {
    let scene: AlertSatScene
    let view: SatView
    let width: Double
    let height: Double
    let focusTrainNo: String?

    static func pillRect(for point: CGPoint, trainNo: String, width: Double, height: Double) -> CGRect {
        let w = max(46.0, Double(trainNo.count) * 8.4 + 16)
        let h = 20.0
        var x = Double(point.x) + 9
        var y = Double(point.y) - 28
        if x + w > width - 4 { x = Double(point.x) - w - 9 }
        if x < 4 { x = 4 }
        if y < 4 { y = Double(point.y) + 9 }
        if y + h > height - 4 { y = height - h - 4 }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    var body: some View {
        Canvas { context, _ in
            guard width > 0, height > 0 else { return }
            let originPoint = SatMapMath.screenPoint(lat: scene.origin.lat, lon: scene.origin.lon, view: view, width: width, height: height)

            // 1) haversine 阈值圆（估算范围）
            if scene.circle.count >= 3 {
                var circlePath = Path()
                for (idx, p) in scene.circle.enumerated() {
                    let pt = SatMapMath.screenPoint(lat: p.lat, lon: p.lon, view: view, width: width, height: height)
                    if idx == 0 { circlePath.move(to: pt) } else { circlePath.addLine(to: pt) }
                }
                circlePath.closeSubpath()
                context.fill(circlePath, with: .color(Theme.gold.opacity(0.07)))
                context.stroke(
                    circlePath,
                    with: .color(Theme.gold.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round, dash: [6, 5])
                )
            }

            // 2) 估算区间连线（仅运行段）
            for m in scene.markers {
                guard let seg = m.segment, seg.count == 2 else { continue }
                let a = SatMapMath.screenPoint(lat: seg[0].lat, lon: seg[0].lon, view: view, width: width, height: height)
                let b = SatMapMath.screenPoint(lat: seg[1].lat, lon: seg[1].lon, view: view, width: width, height: height)
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                let color = m.inThreshold ? Theme.gold : Color(hex: 0xB8C2CE)
                context.stroke(path, with: .color(Color(hex: 0x050B10).opacity(0.55)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                context.stroke(path, with: .color(color.opacity(m.inThreshold ? 0.85 : 0.6)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [5, 4]))
            }

            // 3) 列车估算点（命中实心 / 阈值外最近车次空心）
            for m in scene.markers {
                let pt = SatMapMath.screenPoint(lat: m.lat, lon: m.lon, view: view, width: width, height: height)
                let isFocus = focusTrainNo == m.trainNo
                let color: Color = m.inThreshold ? Theme.gold : Color(hex: 0xD9E4F2)
                if m.inThreshold {
                    let haloR: CGFloat = isFocus ? 18 : 13
                    context.fill(
                        Path(ellipseIn: CGRect(x: pt.x - haloR, y: pt.y - haloR, width: haloR * 2, height: haloR * 2)),
                        with: .color(color.opacity(isFocus ? 0.28 : 0.12))
                    )
                    let coreR: CGFloat = isFocus ? 6.5 : 5.2
                    let core = Path(ellipseIn: CGRect(x: pt.x - coreR, y: pt.y - coreR, width: coreR * 2, height: coreR * 2))
                    context.fill(core, with: .color(color))
                    context.stroke(core, with: .color(Color(hex: 0x050A0E).opacity(0.9)), lineWidth: 1.4)
                } else {
                    let coreR: CGFloat = isFocus ? 7 : 5.6
                    let core = Path(ellipseIn: CGRect(x: pt.x - coreR, y: pt.y - coreR, width: coreR * 2, height: coreR * 2))
                    context.fill(core, with: .color(Color(hex: 0x050A0E).opacity(0.55)))
                    context.stroke(core, with: .color(color.opacity(0.95)), lineWidth: 1.8)
                }

                let rect = AlertsOverlayCanvas.pillRect(for: pt, trainNo: m.trainNo, width: width, height: height)
                let box = Path(roundedRect: rect, cornerRadius: 4)
                context.fill(box, with: .color(Color(hex: 0x050A0F).opacity(0.88)))
                context.stroke(box, with: .color(color.opacity(m.inThreshold ? 0.9 : 0.6)), lineWidth: 1)
                let label = Text("\(m.trainNo) · \(String(format: "%.1f", m.distanceKm))km")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(m.inThreshold ? Theme.gold : Color(hex: 0xD9E4F2))
                context.draw(label, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
            }

            // 4) 本机定位点（用户设备软件定位，仅内存）
            let halo = Path(ellipseIn: CGRect(x: originPoint.x - 16, y: originPoint.y - 16, width: 32, height: 32))
            context.fill(halo, with: .color(Theme.blue.opacity(0.20)))
            let ring = Path(ellipseIn: CGRect(x: originPoint.x - 8, y: originPoint.y - 8, width: 16, height: 16))
            context.fill(ring, with: .color(Theme.blue))
            context.stroke(ring, with: .color(Color.white.opacity(0.92)), lineWidth: 2)
            let dot = Path(ellipseIn: CGRect(x: originPoint.x - 2.6, y: originPoint.y - 2.6, width: 5.2, height: 5.2))
            context.fill(dot, with: .color(Color.white))

            let tagW = 62.0
            let tagH = 18.0
            var tagX = Double(originPoint.x) - tagW / 2
            var tagY = Double(originPoint.y) + 14
            if tagY + tagH > height - 4 { tagY = Double(originPoint.y) - 14 - tagH }
            if tagX < 4 { tagX = 4 }
            if tagX + tagW > width - 4 { tagX = width - tagW - 4 }
            let tagRect = CGRect(x: tagX, y: tagY, width: tagW, height: tagH)
            let tagBox = Path(roundedRect: tagRect, cornerRadius: 4)
            context.fill(tagBox, with: .color(Color(hex: 0x050B10).opacity(0.85)))
            context.stroke(tagBox, with: .color(Theme.blue.opacity(0.8)), lineWidth: 1)
            let tag = Text("本机定位")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Color(hex: 0xF1ECE1))
            context.draw(tag, at: CGPoint(x: tagRect.midX, y: tagRect.midY), anchor: .center)
        }
    }
}
