import SwiftUI
import Combine

// MARK: - 03 运行时刻「本地演示推演」离线回退视图（v1.0.6 起全国铁路运行图数据载入失败且无缓存时显示）
// 原 v1.0.4/v1.0.5 的演示运行图：DemoData / DemoEngine 演示时刻表 + 虚拟时钟，非真实车次时刻。

struct DiagramPoint: Hashable {
    let t: Double
    let i: Int
}

/// 纯布局计算：设计坐标系 1120 × 528（与网页端 SVG viewBox 一致），
/// 时间横轴 + 车站纵轴 + 每趟列车折线 + 车次标签框 + 点击命中测试。
struct DiagramLayout {
    static let W: Double = 1120
    static let H: Double = 528
    static let L: Double = 136
    static let R: Double = 39
    static let T: Double = 42
    static let B: Double = 40

    struct TrainLine: Identifiable {
        let id: String
        let train: DemoTrain
        let delay: Int
        let points: [DiagramPoint]
        let color: Color
        let selected: Bool
        let labelRect: CGRect?
    }

    let route: DemoRoute
    let delays: [String: Int]
    let zoom: Double
    let nowMin: Double
    let selectedID: String?
    let start: Double
    let end: Double
    let ticks: [Int]
    let gridMinor: [Int]
    let trainLines: [TrainLine]

    init(route: DemoRoute, delays: [String: Int], zoom: Double, nowMin: Double, selectedID: String?) {
        self.route = route
        self.delays = delays
        let clampedZoom = max(1, min(2, zoom))
        self.zoom = clampedZoom
        self.nowMin = nowMin
        self.selectedID = selectedID

        let full = DemoEngine.diagramTimes(route: route, delays: delays)
        let fullSpan = max(180.0, Double(full.end - full.start))
        var s = Double(full.start)
        var e = Double(full.end)
        if clampedZoom > 1.001 {
            // 以当前推演时刻为中心截取 fullSpan / zoom 的时间窗口。
            let half = fullSpan / clampedZoom / 2
            let c = max(Double(full.start) + half, min(Double(full.end) - half, nowMin))
            s = max(Double(full.start), c - half)
            e = min(Double(full.end), c + half)
            if e - s < fullSpan / clampedZoom - 1 {
                if s <= Double(full.start) {
                    e = s + fullSpan / clampedZoom
                } else {
                    s = e - fullSpan / clampedZoom
                }
            }
        }
        self.start = s
        self.end = e

        let span = e - s
        let step: Double = span > 600 ? 90 : (span > 360 ? 60 : (span > 180 ? 30 : 15))
        var tickList: [Int] = []
        var t = ceil(s / step) * step
        while t <= e + 0.001 {
            tickList.append(Int(t.rounded()))
            t += step
        }
        self.ticks = tickList

        var minorList: [Int] = []
        var m = ceil(s / 15.0) * 15.0
        while m <= e + 0.001 {
            minorList.append(Int(m.rounded()))
            m += 15
        }
        self.gridMinor = minorList

        let count = route.stations.count
        let yAt: (Int) -> Double = { i in
            DiagramLayout.T + (count <= 1 ? 0 : Double(i) * (DiagramLayout.H - DiagramLayout.T - DiagramLayout.B) / Double(count - 1))
        }
        let xAt: (Double) -> Double = { minute in
            DiagramLayout.L + (minute - s) / (e - s) * (DiagramLayout.W - DiagramLayout.L - DiagramLayout.R)
        }

        var lines: [TrainLine] = []
        for train in route.trains {
            let delay = delays[train.id] ?? 0
            var pts: [DiagramPoint] = []
            for (i, stop) in train.stops.enumerated() {
                if let a = stop.arr { pts.append(DiagramPoint(t: Double(a + delay), i: i)) }
                if let d = stop.dep { pts.append(DiagramPoint(t: Double(d + delay), i: i)) }
            }
            pts.sort { $0.t < $1.t }
            guard let firstPoint = pts.first, let lastPoint = pts.last else { continue }
            let color = DemoEngine.trainColor(train, delay: delay)
            let selected = train.id == selectedID

            // 车次标签：放在线起点附近（labelTime = max(首点, start + span*0.028)），沿线段插值定位。
            var labelRect: CGRect? = nil
            let labelTime = max(firstPoint.t, s + span * 0.028)
            if labelTime <= e && labelTime >= firstPoint.t && labelTime <= lastPoint.t {
                if pts.count >= 2 {
                    for k in 1..<pts.count {
                        let p0 = pts[k - 1]
                        let p1 = pts[k]
                        if labelTime >= p0.t && labelTime <= p1.t {
                            let p = p1.t == p0.t ? 1.0 : (labelTime - p0.t) / (p1.t - p0.t)
                            let y = yAt(p0.i) + Double(p1.i - p0.i) * p
                            let x = xAt(labelTime)
                            let w = Double(train.id.count) * 8.3 + 13
                            labelRect = CGRect(
                                x: min(DiagramLayout.W - DiagramLayout.R - 68, max(DiagramLayout.L + 4, x - 30)),
                                y: max(DiagramLayout.T + 4, y - 24),
                                width: w,
                                height: 16
                            )
                            break
                        }
                    }
                } else {
                    let x = xAt(labelTime)
                    let w = Double(train.id.count) * 8.3 + 13
                    labelRect = CGRect(
                        x: min(DiagramLayout.W - DiagramLayout.R - 68, max(DiagramLayout.L + 4, x - 30)),
                        y: max(DiagramLayout.T + 4, yAt(firstPoint.i) - 24),
                        width: w,
                        height: 16
                    )
                }
            }
            lines.append(TrainLine(id: train.id, train: train, delay: delay, points: pts, color: color, selected: selected, labelRect: labelRect))
        }
        self.trainLines = lines
    }

    var spanMinutes: Double { end - start }

    var nowInChart: Bool { nowMin >= start && nowMin <= end }

    func yAt(_ i: Int) -> Double {
        let count = route.stations.count
        return DiagramLayout.T + (count <= 1 ? 0 : Double(i) * (DiagramLayout.H - DiagramLayout.T - DiagramLayout.B) / Double(count - 1))
    }

    func xAt(_ minute: Double) -> Double {
        DiagramLayout.L + (minute - start) / (end - start) * (DiagramLayout.W - DiagramLayout.L - DiagramLayout.R)
    }

    /// 当前时刻竖线在设计坐标系中的 x（点）。
    var nowXDesign: Double { xAt(nowMin) }

    /// 点击列车线或车次标签选中（坐标系为 Canvas 局部点，scale = 内容宽 / 1120）。
    func hitTrain(at point: CGPoint, scale: CGFloat) -> String? {
        guard scale > 0 else { return nil }
        let px = point.x / scale
        let py = point.y / scale
        let probe = CGPoint(x: px, y: py)
        var best: (id: String, dist: CGFloat)? = nil
        for line in trainLines {
            if let rect = line.labelRect, rect.insetBy(dx: -4, dy: -4).contains(probe) {
                return line.id
            }
            let pts = line.points.map { CGPoint(x: xAt($0.t), y: yAt($0.i)) }
            var dist = CGFloat.greatestFiniteMagnitude
            if pts.count == 1 {
                dist = hypot(probe.x - pts[0].x, probe.y - pts[0].y)
            } else if pts.count > 1 {
                for k in 1..<pts.count {
                    dist = min(dist, demoDistanceToSegment(probe, pts[k - 1], pts[k]))
                }
            }
            if dist <= 20 && (best == nil || dist < best!.dist) {
                best = (line.id, dist)
            }
        }
        return best?.id
    }
}

/// 运行图 Canvas：在 1120 × 528 设计坐标系内按等比缩放绘制（字体按最小可读点数兜底）。
struct DiagramCanvas: View {
    let layout: DiagramLayout
    let contentWidth: CGFloat
    let height: CGFloat

    private var scale: CGFloat { max(contentWidth / CGFloat(DiagramLayout.W), 0.001) }

    var body: some View {
        Canvas { context, _ in
            let s = scale
            context.scaleBy(x: s, y: s)
            draw(&context)
        }
        .frame(width: contentWidth, height: height)
    }

    private func scaledFont(_ design: CGFloat, min minPt: CGFloat) -> CGFloat {
        max(design, minPt / scale)
    }

    private func draw(_ context: inout GraphicsContext) {
        let W = CGFloat(DiagramLayout.W)
        let H = CGFloat(DiagramLayout.H)
        let L = CGFloat(DiagramLayout.L)
        let R = CGFloat(DiagramLayout.R)
        let T = CGFloat(DiagramLayout.T)
        let B = CGFloat(DiagramLayout.B)
        let accent = Theme.gold
        let ink = Theme.textPrimary
        let muted = Theme.textMuted

        // 1. 顶部时间刻度标签
        let tickFont = scaledFont(10, min: 8.5)
        for t in layout.ticks {
            let x = CGFloat(layout.xAt(Double(t)))
            let text = Text(DemoData.minuteLabel(t))
                .font(.appSystem(size: tickFont, weight: .medium, design: .rounded))
                .foregroundColor(muted)
            context.draw(text, at: CGPoint(x: x, y: T - 21), anchor: .center)
        }

        // 2. 15 分钟细网格（整点更淡）
        for t in layout.gridMinor {
            let x = CGFloat(layout.xAt(Double(t)))
            var path = Path()
            path.move(to: CGPoint(x: x, y: T - 6))
            path.addLine(to: CGPoint(x: x, y: H - B))
            let opacity: Double = (t % 60 == 0) ? 0.07 : 0.032
            context.stroke(path, with: .color(accent.opacity(opacity)), lineWidth: 1)
        }

        // 3. 车站横线、站点圆点与站名
        let nameFont = scaledFont(14, min: 11)
        let subFont = scaledFont(9, min: 8)
        for (i, station) in layout.route.stations.enumerated() {
            let y = CGFloat(layout.yAt(i))
            var row = Path()
            row.move(to: CGPoint(x: L, y: y))
            row.addLine(to: CGPoint(x: W - R, y: y))
            context.stroke(row, with: .color(accent.opacity(0.17)), lineWidth: 1)

            let dotRect = CGRect(x: L - 3.3, y: y - 3.3, width: 6.6, height: 6.6)
            let dot = Path(ellipseIn: dotRect)
            context.fill(dot, with: .color(Theme.panel))
            context.stroke(dot, with: .color(accent), lineWidth: 1.3)

            let nameText = Text(station.name)
                .font(.appSystem(size: nameFont, weight: .medium))
                .tracking(0.8)
                .foregroundColor(ink)
            context.draw(nameText, at: CGPoint(x: L - 15, y: y - 1), anchor: .trailing)
            if !station.sub.isEmpty {
                let subText = Text(station.sub)
                    .font(.appSystem(size: subFont))
                    .foregroundColor(muted)
                context.draw(subText, at: CGPoint(x: L - 15, y: y + 15), anchor: .trailing)
            }
        }

        // 4. 列车运行线与当前时刻（裁剪在绘图区内）
        var inner = context
        inner.clip(to: Path(CGRect(x: L, y: T - 2, width: W - L - R + 2, height: H - T - B + 4)))

        for line in layout.trainLines {
            guard !line.points.isEmpty else { continue }
            var path = Path()
            for (idx, pt) in line.points.enumerated() {
                let p = CGPoint(x: CGFloat(layout.xAt(pt.t)), y: CGFloat(layout.yAt(pt.i)))
                if idx == 0 {
                    path.move(to: p)
                } else {
                    path.addLine(to: p)
                }
            }
            let lineWidth: CGFloat = line.selected ? 3.6 : 2.25
            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            if line.selected {
                var glow = inner
                glow.addFilter(.shadow(color: line.color.opacity(0.55), radius: 7))
                glow.stroke(path, with: .color(line.color), style: style)
            } else {
                inner.stroke(path, with: .color(line.color.opacity(0.82)), style: style)
            }

            // 起点 / 终点圆点
            let radius: CGFloat = line.selected ? 5 : 3.4
            if let first = line.points.first, let last = line.points.last {
                let p0 = CGPoint(x: CGFloat(layout.xAt(first.t)), y: CGFloat(layout.yAt(first.i)))
                let p1 = CGPoint(x: CGFloat(layout.xAt(last.t)), y: CGFloat(layout.yAt(last.i)))
                inner.fill(Path(ellipseIn: CGRect(x: p0.x - radius, y: p0.y - radius, width: radius * 2, height: radius * 2)), with: .color(line.color))
                inner.fill(Path(ellipseIn: CGRect(x: p1.x - radius, y: p1.y - radius, width: radius * 2, height: radius * 2)), with: .color(line.color))
            }

            // 车次小框
            if let rect = line.labelRect {
                let box = Path(roundedRect: rect, cornerRadius: 2)
                inner.fill(box, with: .color(Color(hex: 0x080D12).opacity(0.86)))
                inner.stroke(box, with: .color(line.color.opacity(line.selected ? 0.65 : 0.22)), lineWidth: 1)
                let tagFont = scaledFont(10.3, min: 9.5)
                let tag = Text(line.train.id)
                    .font(.appSystem(size: tagFont, weight: .semibold, design: .monospaced))
                    .foregroundColor(line.color)
                inner.draw(tag, at: CGPoint(x: rect.minX + 6, y: rect.midY + 0.5), anchor: .leading)
            }
        }

        // 当前时刻竖虚线
        if layout.nowInChart {
            let nx = CGFloat(layout.xAt(layout.nowMin))
            var cursor = Path()
            cursor.move(to: CGPoint(x: nx, y: T - 7))
            cursor.addLine(to: CGPoint(x: nx, y: H - B + 4))
            inner.stroke(
                cursor,
                with: .color(accent.opacity(0.9)),
                style: StrokeStyle(lineWidth: 1.3, lineCap: .butt, dash: [4, 4])
            )
        }

        // 5. 顶部当前时刻标签（在裁剪区外，位于时间刻度行之上）
        if layout.nowInChart {
            let nx = CGFloat(layout.xAt(layout.nowMin))
            let bw: CGFloat = 49
            let bh: CGFloat = 20
            let bx = min(W - R - 47, max(L + 3, nx - 24))
            let rect = CGRect(x: bx, y: 4, width: bw, height: bh)
            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(accent.opacity(0.95)))
            let badgeText = Text(DemoData.minuteLabel(Int(layout.nowMin.rounded(.down))))
                .font(.appSystem(size: scaledFont(11, min: 10), weight: .bold, design: .monospaced))
                .foregroundColor(Theme.background)
            context.draw(badgeText, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
        }

        // 6. 底部说明
        let foot = Text("横轴 = 时间（从左到右） · 每一条斜线 = 一趟列车 · 横段 = 停站 · 竖虚线 = 当前推演时刻")
            .font(.appSystem(size: scaledFont(9, min: 8)))
            .foregroundColor(muted)
        context.draw(foot, at: CGPoint(x: L, y: H - 9), anchor: .leading)
    }
}

struct TimetableDetailCard: View {
    let train: DemoTrain
    let route: DemoRoute
    let nowMin: Double
    let delay: Int
    let onDelay: () -> Void
    let onClear: () -> Void

    private var status: DemoStatus {
        DemoEngine.routeStatus(train, nowMin: nowMin, delay: delay)
    }

    private var stops: [TimedStop] {
        DemoEngine.stopsWithTimes(train)
    }

    private var info: DemoPositionInfo? {
        DemoEngine.positionInfo(train, route: route, nowMin: nowMin, delay: delay)
    }

    private var currentIndex: Int { info?.idx ?? 0 }

    private var currentLine: String {
        guard let info else { return "—" }
        if info.phase == "running", info.from < stops.count, info.to < stops.count {
            return "\(stops[info.from].station) → \(stops[info.to].station)"
        }
        if info.idx < stops.count { return "\(stops[info.idx].station) 站内" }
        return "—"
    }

    private var nextStation: String {
        guard let info else { return "—" }
        if info.phase == "running" {
            return info.to < stops.count ? stops[info.to].station : "—"
        }
        let travel = DemoEngine.travelOrder(train)
        if let pos = travel.firstIndex(where: { $0.i == info.idx }), pos < travel.count - 1 {
            let nextIdx = travel[pos + 1].i
            return nextIdx < stops.count ? stops[nextIdx].station : "—"
        }
        return "—"
    }

    var body: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("SELECTED SERVICE · 已选列车")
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
                    DemoKV(title: "检票口", value: train.gate.isEmpty ? "—" : train.gate)
                    DemoKV(title: "站台", value: train.platform.isEmpty ? "—" : "\(train.platform) 站台")
                    DemoKV(title: "当前区间", value: currentLine)
                    DemoKV(title: "下一站", value: nextStation)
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

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(stops.enumerated()), id: \.offset) { item in
                        stopRow(item.element, index: item.offset)
                    }
                }
            }
        }
    }

    private func stopRow(_ stop: TimedStop, index: Int) -> some View {
        let a = stop.a.map { $0 + delay }
        let d = stop.d.map { $0 + delay }
        let label: String
        if let a, let d {
            label = "\(DemoData.minuteLabel(a)) / \(DemoData.minuteLabel(d))"
        } else if let a {
            label = DemoData.minuteLabel(a)
        } else if let d {
            label = DemoData.minuteLabel(d)
        } else {
            label = "—"
        }
        let isNow = index == currentIndex
        return HStack(spacing: 8) {
            Circle()
                .fill(isNow ? Theme.gold : Theme.textMuted.opacity(0.55))
                .frame(width: 6, height: 6)
            Text(stop.station)
                .font(.appSystem(size: 12, weight: isNow ? .bold : .regular))
                .foregroundStyle(isNow ? Theme.goldSoft : Theme.textPrimary)
            Spacer(minLength: 6)
            Text(label)
                .font(.appSystem(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(isNow ? Theme.goldSoft : Theme.textSecondary)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isNow ? Theme.gold.opacity(0.10) : Color.clear)
        )
    }
}

struct DemoTimetableFallbackView: View {
    @StateObject private var model = TimetableStore()
    @State private var containerWidth: CGFloat = 360
    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private let baseChartWidth: CGFloat = 820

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
            chartCard
            detailSection

            Text("运行线为本地演示推演时刻（非真实车次时刻），不代表真实车次时刻。点击「模拟晚点」只改动本板块的当前副本。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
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
    }

    // MARK: 控件区（线路页签 + 说明 + 视图缩放）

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
                Text("视图缩放")
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 6)
                DemoSegmentedControl(
                    options: [
                        DemoSegmentedOption(label: "全程", value: 1.0),
                        DemoSegmentedOption(label: "1.5×", value: 1.5),
                        DemoSegmentedOption(label: "2×", value: 2.0)
                    ],
                    selected: model.zoom,
                    onSelect: { model.setZoom($0) }
                )
            }
        }
    }

    // MARK: 运行图卡片 + 图例

    private var chartCard: some View {
        let innerWidth = max(containerWidth - 24, 200)
        let baseWidth = max(innerWidth, baseChartWidth)
        let contentWidth = baseWidth * CGFloat(max(1, min(2, model.zoom)))
        let chartHeight = baseWidth * CGFloat(DiagramLayout.H / DiagramLayout.W)
        let scale = contentWidth / CGFloat(DiagramLayout.W)
        let nowMin = DemoClock.minuteOfMs(model.nowMs)
        let layout = DiagramLayout(
            route: model.route,
            delays: model.delays,
            zoom: model.zoom,
            nowMin: nowMin,
            selectedID: model.selectedID
        )
        let nowXPoint = CGFloat(layout.nowXDesign) * scale
        let viewportWidth = innerWidth

        return Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        ZStack(alignment: .topLeading) {
                            DiagramCanvas(layout: layout, contentWidth: contentWidth, height: chartHeight)
                                .contentShape(Rectangle())
                                .gesture(
                                    SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                                        if let id = layout.hitTrain(at: value.location, scale: scale) {
                                            model.selectTrain(id)
                                        }
                                    }
                                )
                            if layout.nowInChart {
                                // 1pt 宽的定位锚点放在当前时刻竖线上；横向滚动时用 scrollTo 把它滚到视口中央。
                                HStack(spacing: 0) {
                                    Color.clear
                                        .frame(width: max(0, min(contentWidth - 1, nowXPoint - 0.5)), height: 1)
                                    Color.clear
                                        .frame(width: 1, height: 1)
                                        .id("diagram-now-anchor")
                                }
                            }
                        }
                        .frame(width: contentWidth, height: chartHeight, alignment: .topLeading)
                    }
                    .frame(height: chartHeight)
                    .onAppear {
                        DispatchQueue.main.async {
                            if contentWidth > viewportWidth {
                                proxy.scrollTo("diagram-now-anchor", anchor: .center)
                            }
                        }
                    }
                    .onChange(of: model.scrollNonce) { _, _ in
                        guard contentWidth > viewportWidth else { return }
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo("diagram-now-anchor", anchor: .center)
                        }
                    }
                }

                legend
            }
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.route.trains) { train in
                        let active = train.id == model.selectedID
                        let dot = train.isUp ? Theme.toneBlue : Theme.toneGold
                        Button {
                            model.selectTrain(train.id)
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(dot)
                                    .frame(width: 7, height: 7)
                                Text("\(train.number) · \(train.directionLabel)")
                                    .font(.appSystem(size: 11, weight: .semibold))
                                    .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
                    }
                }
                .padding(.vertical, 1)
            }
            Text("点线或标签选中 · 该板内高亮")
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
        }
    }

    // MARK: 已选列车详情卡

    @ViewBuilder
    private var detailSection: some View {
        if let train = model.selectedTrain {
            TimetableDetailCard(
                train: train,
                route: model.route,
                nowMin: DemoClock.minuteOfMs(model.nowMs),
                delay: model.delay(for: train),
                onDelay: { model.delayTrain(train.id, minutes: 10) },
                onClear: { model.clearDelay(train.id) }
            )
        } else {
            Panel(padding: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("SELECTED SERVICE · 已选列车")
                        .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(Theme.gold)
                    Text("点击运行图中的一条线，或点击下方车次标签。这里会显示它的到开时刻、停站和推演状态。")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
