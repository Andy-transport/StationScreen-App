import SwiftUI
import Combine

// MARK: - 04 列车位置：线路示意（对照网页端 positionMapSVG / renderPosition / positionSideHTML）

/// 线路示意图布局：设计坐标系 1040 × 480，坐标取自 ROUTE_SEED[...].layout（不按地理投影）。
struct SchematicLayout {
    static let W: Double = 1040
    static let H: Double = 480

    struct StationNode: Identifiable {
        let id: Int
        let point: DemoPoint
        let name: String
        let sub: String
        let labelDy: Double
    }

    struct Marker: Identifiable {
        let id: String
        let train: DemoTrain
        let point: DemoPoint
        let dy: Double
        let color: Color
        let isSelected: Bool
        let pillW: Double
        let labelDx: Double
        let labelDy: Double

        var pillRect: CGRect {
            CGRect(x: point.x + labelDx, y: point.y + dy + labelDy, width: pillW, height: 25)
        }
    }

    let route: DemoRoute
    let stations: [StationNode]
    let markers: [Marker]

    init(route: DemoRoute, delays: [String: Int], selectedID: String?, nowMin: Double) {
        self.route = route
        let pts = route.layout

        // 站点（同一点的重复站点跳过，如环线终点哈尔滨）
        var nodes: [StationNode] = []
        var reserved: [CGRect] = []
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
            let below = p.y < 190
            let dy: Double = below ? 29 : -40
            let nameW = max(48.0, Double(st.name.count) * 15)
            reserved.append(CGRect(x: p.x - nameW / 2, y: p.y + dy - 15, width: nameW, height: 31))
            nodes.append(StationNode(id: i, point: p, name: st.name, sub: st.sub, labelDy: dy))
        }
        self.stations = nodes

        struct RawMarker {
            var train: DemoTrain
            var info: DemoPositionInfo
            var point: DemoPoint
            var dy: Double
            var color: Color
            var isSelected: Bool
            var pillW: Double
            var labelDx: Double
            var labelDy: Double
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
                p = DemoPoint(
                    x: a.x + (b.x - a.x) * info.progress,
                    y: a.y + (b.y - a.y) * info.progress
                )
            }
            raw.append(RawMarker(
                train: train, info: info, point: p, dy: 0,
                color: DemoEngine.trainColor(train, delay: delay),
                isSelected: train.id == selectedID,
                pillW: Double(train.number.count) * 8.8 + 19,
                labelDx: 12, labelDy: -16
            ))
        }

        // 同站停靠 / 候车的多车沿 y 错开 22；运行中的车保持在站间连线上
        var stacked: [RawMarker] = []
        for idx in raw.indices {
            if raw[idx].info.phase == "running" { continue }
            let p = raw[idx].point
            let same = stacked.filter { hypot($0.point.x - p.x, $0.point.y - p.y) < 6 }.count
            if same > 0 {
                let sign: Double = same % 2 == 1 ? 1 : -1
                raw[idx].dy = sign * Double((same + 1) / 2) * 22
            }
            stacked.append(raw[idx])
        }

        // 贪心避让标签（避开站名与其它 pill），选中的车优先
        func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
            a.minX < b.maxX + 3 && a.maxX + 3 > b.minX && a.minY < b.maxY + 3 && a.maxY + 3 > b.minY
        }
        var used = reserved
        let order = raw.indices.sorted { lhs, rhs in
            let l = raw[lhs].isSelected ? 0 : 1
            let r = raw[rhs].isSelected ? 0 : 1
            if l != r { return l < r }
            return lhs < rhs
        }
        for idx in order {
            let m = raw[idx]
            let cy = m.point.y + m.dy
            let w = m.pillW
            let px = m.point.x
            let candidates: [(Double, Double)] = [
                (12, -16), (12, 10), (-w - 12, -16), (-w - 12, 10),
                (12, -68), (12, 62), (-w - 12, -68), (-w - 12, 62),
                (12, -41), (12, 35), (-w - 12, -41), (-w - 12, 35)
            ]
            var chosen: (Double, Double)? = nil
            for (dx, dy) in candidates {
                let rect = CGRect(x: px + dx, y: cy + dy, width: w, height: 25)
                if !used.contains(where: { overlaps(rect, $0) }) {
                    chosen = (dx, dy)
                    break
                }
            }
            let pick: (Double, Double) = chosen ?? (12, 10)
            raw[idx].labelDx = pick.0
            raw[idx].labelDy = pick.1
            used.append(CGRect(x: px + pick.0, y: cy + pick.1, width: w, height: 25))
        }

        self.markers = raw.map { m in
            Marker(
                id: m.train.id, train: m.train, point: m.point, dy: m.dy,
                color: m.color, isSelected: m.isSelected, pillW: m.pillW,
                labelDx: m.labelDx, labelDy: m.labelDy
            )
        }
    }

    /// 点击列车点 / 标签选中（Canvas 局部点坐标，scale = 内容宽 / 1040）。
    func hitMarker(at point: CGPoint, scale: CGFloat) -> String? {
        guard scale > 0 else { return nil }
        let probe = CGPoint(x: point.x / scale, y: point.y / scale)
        for m in markers where m.pillRect.insetBy(dx: -4, dy: -4).contains(probe) {
            return m.id
        }
        var best: (id: String, dist: CGFloat)? = nil
        for m in markers {
            let c = CGPoint(x: m.point.x, y: m.point.y + m.dy)
            let d = hypot(probe.x - c.x, probe.y - c.y)
            if d <= 26 && (best == nil || d < best!.dist) {
                best = (m.id, d)
            }
        }
        return best?.id
    }
}

/// 线路示意 Canvas：暗金风格，实时逐秒插值列车位置与状态配色。
struct SchematicCanvas: View {
    let layout: SchematicLayout
    let contentWidth: CGFloat
    let height: CGFloat

    private var scale: CGFloat { max(contentWidth / CGFloat(SchematicLayout.W), 0.001) }

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            draw(&context)
        }
        .frame(width: contentWidth, height: height)
    }

    private func scaledFont(_ design: CGFloat, min minPt: CGFloat) -> CGFloat {
        max(design, minPt / scale)
    }

    private func draw(_ context: inout GraphicsContext) {
        let W = CGFloat(SchematicLayout.W)
        let H = CGFloat(SchematicLayout.H)
        let accent = Theme.gold
        let lightInk = Color(hex: 0xF1ECE1)

        // 装饰网格
        var gx = 44.0
        while gx < Double(W) {
            var p = Path()
            p.move(to: CGPoint(x: gx, y: 22))
            p.addLine(to: CGPoint(x: gx, y: Double(H) - 18))
            context.stroke(p, with: .color(accent.opacity(0.036)), lineWidth: 1)
            gx += 73
        }
        var gy = 31.0
        while gy < Double(H) {
            var p = Path()
            p.move(to: CGPoint(x: 22, y: gy))
            p.addLine(to: CGPoint(x: Double(W) - 22, y: gy))
            context.stroke(p, with: .color(accent.opacity(0.036)), lineWidth: 1)
            gy += 61
        }

        // 等高线装饰
        contour(&context, cx: 146, cy: 108, rx: 135, ry: 67, angle: -14, accent: accent)
        contour(&context, cx: 152, cy: 112, rx: 102, ry: 49, angle: -14, accent: accent)
        contour(&context, cx: 887, cy: 380, rx: 184, ry: 73, angle: 11, accent: accent)
        contour(&context, cx: 889, cy: 377, rx: 145, ry: 55, angle: 11, accent: accent)

        // 线路折线（宽光带 + 渐变主线 + 点划线）
        let pts = layout.route.layout
        if pts.count >= 2 {
            var line = Path()
            line.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
            for pt in pts.dropFirst() {
                line.addLine(to: CGPoint(x: pt.x, y: pt.y))
            }
            context.stroke(line, with: .color(accent.opacity(0.16)), style: StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round))
            context.stroke(
                line,
                with: .linearGradient(
                    Gradient(colors: [accent.opacity(0.25), accent.opacity(0.85), accent.opacity(0.25)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: W, y: 0)
                ),
                style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
            )
            context.stroke(line, with: .color(accent.opacity(0.7)), style: StrokeStyle(lineWidth: 1, lineCap: .butt, dash: [2, 11]))
        }

        // 站点圆点与站名
        let nameFont = scaledFont(14, min: 11)
        let subFont = scaledFont(9, min: 8)
        for node in layout.stations {
            let p = CGPoint(x: node.point.x, y: node.point.y)
            let outer = Path(ellipseIn: CGRect(x: p.x - 12, y: p.y - 12, width: 24, height: 24))
            context.fill(outer, with: .color(Color(hex: 0x080D12).opacity(0.75)))
            context.stroke(outer, with: .color(accent.opacity(0.23)), lineWidth: 1)
            let inner = Path(ellipseIn: CGRect(x: p.x - 5.2, y: p.y - 5.2, width: 10.4, height: 10.4))
            context.fill(inner, with: .color(Theme.panelRaised))
            context.stroke(inner, with: .color(accent), lineWidth: 2)

            let nameText = Text(node.name)
                .font(.appSystem(size: nameFont, weight: .medium))
                .tracking(0.8)
                .foregroundColor(Theme.textPrimary)
            context.draw(nameText, at: CGPoint(x: p.x, y: p.y + node.labelDy - 5), anchor: .center)
            if !node.sub.isEmpty {
                let subText = Text(node.sub)
                    .font(.appSystem(size: subFont))
                    .foregroundColor(Theme.textMuted)
                context.draw(subText, at: CGPoint(x: p.x, y: p.y + node.labelDy + 10), anchor: .center)
            }
        }

        // 列车标记：未选中先画，选中的最后（光环与标签在最上层）
        let ordered = layout.markers.sorted { lhs, rhs in
            let l = lhs.isSelected ? 1 : 0
            let r = rhs.isSelected ? 1 : 0
            return l < r
        }
        let pillFont = scaledFont(13, min: 10.5)
        for m in ordered {
            let cx = m.point.x
            let cy = m.point.y + m.dy
            let haloR: CGFloat = m.isSelected ? 23 : 17
            context.fill(
                Path(ellipseIn: CGRect(x: cx - haloR, y: cy - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(m.color.opacity(m.isSelected ? 0.15 : 0.065))
            )
            let coreR: CGFloat = m.isSelected ? 8 : 6.5
            let core = Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2))
            var glow = context
            glow.addFilter(.shadow(color: m.color.opacity(0.8), radius: 6))
            glow.fill(core, with: .color(m.color))
            context.fill(Path(ellipseIn: CGRect(x: cx - 2.1, y: cy - 2.1, width: 4.2, height: 4.2)), with: .color(Color(hex: 0x061017)))

            let rect = m.pillRect
            let box = Path(roundedRect: rect, cornerRadius: 4)
            context.fill(box, with: .color(Color(hex: 0x060B0F).opacity(0.88)))
            context.stroke(box, with: .color(m.color.opacity(m.isSelected ? 0.95 : 0.35)), lineWidth: 1)
            let text = Text(m.train.number)
                .font(.appSystem(size: pillFont, weight: .semibold, design: .monospaced))
                .foregroundColor(m.isSelected ? m.color : lightInk)
            context.draw(text, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
        }

        // 角标文字
        let caption = Text("SCHEMATIC MAP · 线路示意，不按真实比例")
            .font(.appSystem(size: scaledFont(9, min: 8), weight: .medium))
            .tracking(0.9)
            .foregroundColor(Theme.textMuted)
        context.draw(caption, at: CGPoint(x: 26, y: 28), anchor: .leading)
        let note = Text(layout.route.note)
            .font(.appSystem(size: scaledFont(10, min: 8.5)))
            .foregroundColor(Theme.textMuted)
        context.draw(note, at: CGPoint(x: W - 25, y: H - 22), anchor: .trailing)
    }

    private func contour(_ context: inout GraphicsContext, cx: Double, cy: Double, rx: Double, ry: Double, angle: Double, accent: Color) {
        var c = context
        c.translateBy(x: cx, y: cy)
        c.rotate(by: .degrees(angle))
        let rect = CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)
        c.stroke(Path(ellipseIn: rect), with: .color(accent.opacity(0.085)), lineWidth: 1)
    }
}

/// 「ON THE LINE · 本线列车 / 列车位置」列表：有实时位置的车排前。
struct PositionSideList: View {
    let route: DemoRoute
    let delays: [String: Int]
    let selectedID: String?
    let nowMin: Double
    let onSelect: (String) -> Void

    private var sortedTrains: [DemoTrain] {
        let indexed = Array(route.trains.enumerated())
        let sorted = indexed.sorted { lhs, rhs in
            let l = DemoEngine.positionInfo(lhs.element, route: route, nowMin: nowMin, delay: delays[lhs.element.id] ?? 0) != nil ? 0 : 1
            let r = DemoEngine.positionInfo(rhs.element, route: route, nowMin: nowMin, delay: delays[rhs.element.id] ?? 0) != nil ? 0 : 1
            if l != r { return l < r }
            return lhs.offset < rhs.offset
        }
        return sorted.map { $0.element }
    }

    var body: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ON THE LINE · 本线列车")
                            .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(1.0)
                            .foregroundStyle(Theme.gold)
                        Text("列车位置")
                            .font(.appSystem(size: 18, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 6)
                    MicroBadge(text: "本地推演", color: Theme.gray)
                }
                VStack(spacing: 6) {
                    ForEach(sortedTrains) { train in
                        row(train)
                    }
                }
            }
        }
    }

    private func row(_ train: DemoTrain) -> some View {
        let delay = delays[train.id] ?? 0
        let status = DemoEngine.routeStatus(train, nowMin: nowMin, delay: delay)
        let active = train.id == selectedID
        let color = DemoEngine.trainColor(train, delay: delay)
        return Button {
            onSelect(train.id)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(train.number)
                    .font(.appSystem(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(active ? Theme.goldSoft : Theme.textPrimary)
                Text("\(train.origin) → \(train.destination)")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Text(status.label)
                    .font(.appSystem(size: 11, weight: .semibold))
                    .foregroundStyle(status.color.color)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Theme.gold.opacity(0.10) : Theme.panelRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(active ? Theme.borderStrong : Theme.border.opacity(0.6), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// 「POSITION · 当前推断」详情卡：状态、当前阶段、所在区间、检票口 / 站台。
struct PositionDetailCard: View {
    let train: DemoTrain
    let route: DemoRoute
    let nowMin: Double
    let delay: Int
    let onDelay: () -> Void
    let onClear: () -> Void

    private var status: DemoStatus {
        DemoEngine.routeStatus(train, nowMin: nowMin, delay: delay)
    }

    private var info: DemoPositionInfo? {
        DemoEngine.positionInfo(train, route: route, nowMin: nowMin, delay: delay)
    }

    private var intervalText: String {
        guard let info else { return "—" }
        if info.phase == "running", info.from < route.stations.count, info.to < route.stations.count {
            return "\(route.stations[info.from].name) → \(route.stations[info.to].name)"
        }
        if info.idx < route.stations.count {
            return route.stations[info.idx].name
        }
        return "—"
    }

    private var gatePlatformText: String {
        let gate = train.gate.isEmpty ? "—" : train.gate
        let platform = train.platform.isEmpty ? "—" : train.platform
        return "\(gate) / \(platform)"
    }

    var body: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("POSITION · 当前推断")
                    .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.0)
                    .foregroundStyle(Theme.gold)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(train.number)
                        .font(.appSystem(size: 30, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                    Text("\(train.type) · \(train.directionLabel)")
                        .font(.appSystem(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }

                HStack(spacing: 6) {
                    Text(train.origin)
                        .font(.appSystem(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Image(systemName: "arrow.right")
                        .font(.appSystem(size: 11, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    Text(train.destination)
                        .font(.appSystem(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10, alignment: .leading),
                        GridItem(.flexible(), spacing: 10, alignment: .leading)
                    ],
                    alignment: .leading,
                    spacing: 10
                ) {
                    DemoKV(title: "状态", value: status.label)
                    DemoKV(title: "当前阶段", value: info?.label ?? "—")
                    DemoKV(title: "所在区间", value: intervalText)
                    DemoKV(title: "检票口 / 站台", value: gatePlatformText)
                }

                HStack(spacing: 8) {
                    DemoStatusPill(status: status)
                    if delay > 0 {
                        Text("推演晚点 +\(delay) 分")
                            .font(.appSystem(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .overlay(Capsule().stroke(Theme.orange.opacity(0.40), lineWidth: 1))
                            .fixedSize()
                    }
                    Spacer(minLength: 0)
                }

                DemoDelayActions(onDelay: onDelay, onClear: onClear)
            }
        }
    }
}

struct PositionView: View {
    @StateObject private var model = PositionStore()
    @State private var containerWidth: CGFloat = 360
    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private let baseSchematicWidth: CGFloat = 860

    private var satellite: Bool { model.mapMode == "satellite" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DemoStationSwitch(stationID: model.stationID) { id in
                model.setStation(id)
            }

            VirtualClockBar(
                clock: model.clock,
                nowMs: model.nowMs,
                onToggle: { model.toggleClock() },
                onSpeed: { model.setSpeed($0) },
                onJump: { hour, minute in model.jump(hour: hour, minute: minute) }
            )

            controls
            mapCard
            sideList
            detailSection
            disclaimer
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 112)
        .frame(maxWidth: Theme.contentMaxWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: DemoWidthKey.self, value: geo.size.width)
            }
        )
        .onPreferenceChange(DemoWidthKey.self) { value in
            if value > 0 && abs(value - containerWidth) > 0.5 {
                containerWidth = value
            }
        }
        .onReceive(ticker) { date in
            model.tick(date)
        }
        .onReceive(NotificationCenter.default.publisher(for: .resetPosition)) { _ in
            model.resetToDefaults()
        }
    }

    // MARK: 控件区（线路页签 + 说明 + 底图模式）

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            DemoRouteTabs(routes: model.routes, activeID: model.routeID) { id in
                model.setRoute(id)
            }
            Text(model.route.note)
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text("底图")
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 6)
                DemoSegmentedControl(
                    options: [
                        DemoSegmentedOption(label: "线路示意", value: "schematic"),
                        DemoSegmentedOption(label: "卫星底图", value: "satellite")
                    ],
                    selected: model.mapMode,
                    onSelect: { model.setMapMode($0) }
                )
            }
        }
    }

    // MARK: 地图卡片

    private var mapCard: some View {
        let innerWidth = max(containerWidth - 56, 200)
        let nowMs = model.nowMs
        let nowMin = DemoClock.minuteOfMs(nowMs)
        let route = model.route

        return Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(satellite ? "SATELLITE BASE · \(route.short) · 本地演示" : "ROUTE SCHEMATIC · \(route.short)")
                            .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(Theme.gold)
                        Text(route.name)
                            .font(.appSystem(size: 20, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(satellite ? "卫星底图可拖动、双指缩放；站点为近似演示坐标，线路为站点间直线示意。" : route.note)
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    Text(DemoClock.clockText(nowMs, seconds: true))
                        .font(.appSystem(size: 13, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .liquidGlass(tone: .neutral)
                        .fixedSize()
                }

                if satellite {
                    SatelliteMapView(
                        route: route,
                        delays: model.delays,
                        selectedID: model.selectedID,
                        nowMin: nowMin,
                        mapHeight: max(300, min(460, innerWidth * 0.78)),
                        onSelect: { id in model.selectTrain(id) }
                    )
                } else {
                    schematicMap(innerWidth: innerWidth, nowMin: nowMin)
                }

                mapFooter
            }
        }
    }

    private func schematicMap(innerWidth: CGFloat, nowMin: Double) -> some View {
        let baseWidth = max(innerWidth, baseSchematicWidth)
        let height = baseWidth * CGFloat(SchematicLayout.H / SchematicLayout.W)
        let scale = baseWidth / CGFloat(SchematicLayout.W)
        let layout = SchematicLayout(
            route: model.route,
            delays: model.delays,
            selectedID: model.selectedID,
            nowMin: nowMin
        )
        return ScrollView(.horizontal, showsIndicators: false) {
            SchematicCanvas(layout: layout, contentWidth: baseWidth, height: height)
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                        if let id = layout.hitMarker(at: value.location, scale: scale) {
                            model.selectTrain(id)
                        }
                    }
                )
        }
        .frame(height: height)
        .background(Theme.panelRaised.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var mapFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            DemoLegend()
            Text(satellite ? "底图 © Esri · 演示叠加层 · 非真实列车定位 · 逐秒更新" : "线路示意 · 位置随本板块时钟逐秒更新")
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 本线列车列表

    private var sideList: some View {
        PositionSideList(
            route: model.route,
            delays: model.delays,
            selectedID: model.selectedID,
            nowMin: DemoClock.minuteOfMs(model.nowMs),
            onSelect: { id in model.selectTrain(id) }
        )
    }

    // MARK: 当前推断详情卡

    @ViewBuilder
    private var detailSection: some View {
        if let train = model.selectedTrain {
            PositionDetailCard(
                train: train,
                route: model.route,
                nowMin: DemoClock.minuteOfMs(model.nowMs),
                delay: model.delay(for: train),
                onDelay: { model.delayTrain(train.id, minutes: 10) },
                onClear: { model.clearDelay(train.id) }
            )
        } else {
            Panel(padding: 14) {
                Text("点击线路上的列车编号，或在上方列表选择一趟车。")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: 免责说明

    private var disclaimer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Panel(padding: 12) {
                Text("位置由本板块的时刻表与虚拟时钟插值推演，非真实列车定位。卫星底图只更换背景，不改变位置推演；切换本站或其它板块的时钟，不会改变这里。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(satellite
                 ? "所有列车位置均为根据演示时刻表插值得到的推演位置，不代表真实列车所在位置。卫星底图仅使用公开影像（Esri World Imagery，需联网）：站点是近似演示坐标，线路是站点间直线示意，不代表实际铁路走向；列车标记仍是本地推演，不是真实列车定位。拖动、双指缩放只改变视野。"
                 : "所有列车位置均为根据演示时刻表插值得到的推演位置，不代表真实列车所在位置。线路形状只是示意，不是比例地图。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
