import SwiftUI
import Combine

// MARK: - 03 运行时刻：全国铁路运行图（对照网页端 http://39.106.52.177:4310/#/timetable）
// 运行时拉取 /site/rail_data.js（约 3.4 MB，路路通离线线路包）→ 解析并缓存到 Caches/rail_data.js；
// 离线优先用缓存；首次离线且无缓存时回退到 DemoData / DemoEngine 的本地演示推演（DemoTimetableFallbackView）。

enum RailPalette {
    static var surface: Color { Theme.isFestive ? Color(hex: 0x6E0B18) : Color(hex: 0x05090E) }
    static var plotBg: Color { Theme.isFestive ? Color(hex: 0x7A0F1E) : Color(hex: 0x080E17) }
    static let grid = Color(red: 140 / 255.0, green: 168 / 255.0, blue: 205 / 255.0).opacity(0.17)
    static let line = Color(hex: 0x5B8FE0)
    static let lineHi = Color(hex: 0x8FC0FF)
    static let dot = Color(hex: 0x4F8FEC)
    static let now = Color(hex: 0xEEF3FB)
    static let veil = Color(red: 5 / 255.0, green: 9 / 255.0, blue: 14 / 255.0).opacity(0.62)
    static let label = Color(hex: 0x9DB2CF)
}

private struct RailDragBase {
    let cx: Double
    let cy: Double
    let sx0: Double
    let sx1: Double
    let t0: Double
    let t1: Double
}

private struct RailPinchBase {
    let zoom: Double
    let cx: Double
    let cy: Double
}

struct TimetableView: View {
    @StateObject private var model = RailTimetableStore()
    @State private var chartWidth: CGFloat = 320
    @State private var showLinePicker = false
    @State private var toastMessage: String?
    @State private var toastNonce = 0
    @State private var dragBase: RailDragBase?
    @State private var pinchBase: RailPinchBase?

    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VirtualClockBar(
                clock: model.clock,
                nowMs: model.nowMs,
                onToggle: { model.toggleClock() },
                onSpeed: { model.setSpeed($0) },
                onJump: { hour, minute in model.jump(hour: hour, minute: minute) }
            )

            headerSection
            toolbarSection
            chartSection

            if let line = model.currentLine {
                detailSection(line)
            }

            footerView

            if isOfflineFallback {
                fallbackSection
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 112)
        .frame(maxWidth: Theme.contentMaxWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
        .onReceive(ticker) { date in
            model.tick(date)
        }
        .onAppear {
            model.activate()
        }
        .onReceive(NotificationCenter.default.publisher(for: .resetTimetable)) { _ in
            model.resetToDefaults()
            showToast("已重置 03 运行时刻的本地偏好")
        }
        .sheet(isPresented: $showLinePicker) {
            RailLinePickerSheet(
                lines: model.dataset?.lines ?? [],
                typeLabels: model.dataset?.typeLabels ?? [:],
                currentName: model.lineName
            ) { name in
                model.selectLine(name)
                if let line = model.currentLine, line.name == name {
                    if line.isDrawable {
                        showToast("已切换到「\(name)」")
                    } else {
                        showToast("已切换到「\(name)」· 该线路离线包中无可绘站序")
                    }
                }
            }
            .presentationBackground { AppBackground() }
        }
        .overlay(alignment: .top) {
            if let message = toastMessage {
                Text(message)
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .liquidGlass(tone: .selected)
                    .padding(.top, 6)
                    .transition(.opacity)
            }
        }
    }

    private var isOfflineFallback: Bool {
        if model.dataset == nil, case .failed = model.status { return true }
        return false
    }

    private func showToast(_ text: String) {
        toastMessage = text
        toastNonce += 1
        let nonce = toastNonce
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            if toastNonce == nonce {
                toastMessage = nil
            }
        }
    }

    // MARK: 头部

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("运行图 · \(model.currentLine?.name ?? model.lineName)")
                    .font(.appSystem(size: 17, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Button {
                    model.refresh()
                } label: {
                    HStack(spacing: 4) {
                        if model.isRefreshing {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(Theme.goldSoft)
                        }
                        Text(model.isRefreshing ? "刷新中…" : "刷新数据")
                            .font(.appSystem(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
                }
                .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                .disabled(model.isRefreshing)
                .accessibilityLabel("刷新运行图数据")
            }
            if let line = model.currentLine {
                Text(metaText(for: line))
                    .font(.appSystem(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let err = model.lastError, model.dataset != nil {
                Text("刷新失败：\(err) · 正在使用\(model.loadedFromCache ? "本地缓存" : "上次载入的数据")")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func metaText(for line: RailLine) -> String {
        "\(model.typeLabel(line.type)) · \(line.km) km · 共 \(line.displayTrains.count) 列（原表 \(line.trainCount) 条，已合并时刻变体）"
    }

    // MARK: 工具条

    private var toolbarSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("拖动平移 · 双指缩放 · 点击运行线或圆点在下方查看停站")
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    toolbarButton("跟随", active: model.follow, a11y: "跟随当前推演时刻") {
                        model.toggleFollow()
                    }
                    toolbarButton("全景", active: false, a11y: "全景运行图") {
                        model.resetAll()
                    }
                    toolbarButton("＋", active: false, a11y: "放大运行图") {
                        model.zoomIn()
                    }
                    toolbarButton("－", active: false, a11y: "缩小运行图") {
                        model.zoomOut()
                    }
                    Text("\(Int((model.zoom * 100).rounded()))%")
                        .font(.appSystem(size: 12, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 4)
                    toolbarButton("线路选择", active: false, a11y: "线路选择") {
                        showLinePicker = true
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func toolbarButton(_ title: String, active: Bool, a11y: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.appSystem(size: 12, weight: .semibold))
                .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .contentShape(Capsule())
        }
        .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
        .accessibilityLabel(a11y)
    }

    // MARK: 运行图

    private var chartSection: some View {
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                chartBody
                if let line = model.currentLine, line.isDrawable {
                    legendView(line)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: DemoWidthKey.self, value: geo.size.width)
                }
            )
        }
        .onPreferenceChange(DemoWidthKey.self) { value in
            if value > 0 && abs(value - chartWidth) > 0.5 {
                chartWidth = max(value, 160)
            }
        }
    }

    @ViewBuilder
    private var chartBody: some View {
        if let line = model.currentLine {
            if line.isDrawable {
                if let geom = model.geometry(narrow: chartWidth <= 620, nowMin: model.nowMin) {
                    diagramView(line: line, geom: geom, width: chartWidth)
                } else {
                    loadingView
                }
            } else {
                emptyLineView(line)
            }
        } else if case .failed(let message) = model.status {
            errorView(message)
        } else {
            loadingView
        }
    }

    private func diagramView(line: RailLine, geom: RailGeometry, width: CGFloat) -> some View {
        let height = width * CGFloat(geom.H / geom.W)
        return RailDiagramCanvas(
            line: line,
            geometry: geom,
            delays: model.delays,
            selected: model.selected,
            nowMin: model.nowMin,
            contentWidth: width
        )
        .contentShape(Rectangle())
        .gesture(diagramDrag(geom: geom, width: width, height: height))
        .simultaneousGesture(diagramMagnify(geom: geom))
    }

    private func diagramDrag(geom: RailGeometry, width: CGFloat, height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragBase == nil {
                    dragBase = RailDragBase(
                        cx: geom.centerCx, cy: geom.centerCy,
                        sx0: geom.sx0, sx1: geom.sx1, t0: geom.t0, t1: geom.t1
                    )
                }
                let tx = value.translation.width
                let ty = value.translation.height
                if hypot(tx, ty) < 5 { return }
                guard let base = dragBase else { return }
                let dx = Double(tx) / Double(max(width, 1))
                let dy = Double(ty) / Double(max(height, 1))
                let ncx = base.cx - dx * (base.sx1 - base.sx0)
                let ncy = base.cy - dy * (base.t1 - base.t0)
                model.pan(cx: ncx, cy: ncy)
            }
            .onEnded { value in
                let moved = hypot(value.translation.width, value.translation.height)
                let didPan = dragBase != nil
                dragBase = nil
                if moved < 5 {
                    if let line = model.currentLine,
                       let code = geom.hitTest(point: value.location, contentWidth: width, line: line, delays: model.delays, nowMin: model.nowMin) {
                        model.selectTrain(code)
                    }
                } else if didPan {
                    model.persist()
                }
            }
    }

    private func diagramMagnify(geom: RailGeometry) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .onChanged { value in
                if pinchBase == nil {
                    pinchBase = RailPinchBase(zoom: geom.zoom, cx: geom.centerCx, cy: geom.centerCy)
                }
                guard let base = pinchBase else { return }
                let ax = Double(value.startAnchor.x) * geom.W
                let ay = Double(value.startAnchor.y) * geom.H
                model.applyPinch(
                    baseZoom: base.zoom, baseCx: base.cx, baseCy: base.cy,
                    anchorX: ax, anchorY: ay,
                    magnification: Double(value.magnification), narrow: geom.narrow
                )
            }
            .onEnded { _ in
                pinchBase = nil
            }
    }

    private var loadingView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ProgressView()
                    .tint(Theme.gold)
                Text("正在加载运行图…")
                    .font(.appSystem(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("首次进入时载入离线线路包（约 3.4 MB），之后按线路切换。")
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("运行图数据加载失败")
                .font(.appSystem(size: 15, weight: .semibold))
                .foregroundStyle(Theme.red)
            Text(message)
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("离线包 site/rail_data.js 未能载入；不影响其它板块。")
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.refresh()
            } label: {
                Text(model.isRefreshing ? "正在重试…" : "重试加载")
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
            }
            .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .primary))
            .disabled(model.isRefreshing)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func emptyLineView(_ line: RailLine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("该线路在离线包中无可绘站序 / 不足 2 站")
                .font(.appSystem(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("「\(line.name)」有 \(line.stationCount) 个有序停站、\(line.refCount) 个车次引用、\(line.trainCount) 趟可绘列车；没有足够的站序和车次，不能画出运行线。")
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showLinePicker = true
            } label: {
                Text("换一条线路")
                    .font(.appSystem(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.goldSoft)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
            }
            .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .selected))
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legendView(_ line: RailLine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    legendItem("列车运行线") {
                        Rectangle()
                            .fill(RailPalette.line)
                            .frame(width: 16, height: 2)
                    }
                    legendItem("在途位置") {
                        Circle()
                            .fill(RailPalette.dot)
                            .frame(width: 8, height: 8)
                    }
                    legendItem("当前时刻") {
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { _ in
                                Rectangle()
                                    .fill(Theme.gold)
                                    .frame(width: 4, height: 1.5)
                            }
                        }
                        .frame(width: 16, height: 8)
                    }
                    legendItem("已通过区段") {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.black.opacity(0.6))
                            .frame(width: 14, height: 9)
                            .overlay(
                                RoundedRectangle(cornerRadius: 2)
                                    .stroke(Theme.border, lineWidth: 0.5)
                            )
                    }
                }
                .padding(.vertical, 1)
            }
            Text("共 \(line.displayTrains.count) 个车次 · 原表 \(line.trainCount) 条运行线（末尾字母是内部时刻变体，已合并显示）· 点击运行线或圆点查看停站")
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func legendItem<Symbol: View>(_ title: String, @ViewBuilder symbol: () -> Symbol) -> some View {
        HStack(spacing: 5) {
            symbol()
            Text(title)
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize()
        }
    }

    // MARK: 已选列车

    @ViewBuilder
    private func detailSection(_ line: RailLine) -> some View {
        if line.isDrawable, let train = model.currentTrain {
            RailDetailCard(
                line: line,
                train: train,
                typeLabel: model.typeLabel(line.type),
                nowMin: model.nowMin,
                delay: model.delay(for: train.code),
                onDelay: { model.delayTrain(train.code, minutes: 10) },
                onClear: { model.clearDelay(train.code) }
            )
        } else {
            Panel(padding: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("SELECTED SERVICE · 已选列车")
                        .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(Theme.gold)
                    Text(line.isDrawable ? "点击运行图中的一条线或一个在途圆点，这里会显示它的到开时刻与停站。" : "这条线路在离线包中没有可绘车次。换一条线路后，可点击运行线查看停站。")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: 数据口径脚注

    private var footerView: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let meta = model.dataset?.meta {
                Text(sourceLine(meta))
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(footnoteText)
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("站序与时刻来自路路通离线包（非官方、非实时），不含正晚点、余票、检票口，不构成出行依据。本站时钟是虚拟推演，不关联大屏或位置板块。")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sourceLine(_ meta: RailMeta) -> String {
        var parts: [String] = []
        if let v = meta.dataVersion, !v.isEmpty { parts.append("dataVersion \(v)") }
        if let b = meta.builtAt, !b.isEmpty { parts.append("builtAt \(b)") }
        parts.append("当前来源：\(model.loadedFromCache ? "本地缓存 Caches/rail_data.js" : "在线拉取 /site/rail_data.js")")
        return "离线线路包 · " + parts.joined(separator: " · ")
    }

    private var footnoteText: String {
        let countsText: String
        if let c = model.counts {
            countsText = "共 \(c.lines) 条线路（高速 \(c.high) / 普速 \(c.normal) / 普高共线 \(c.mixed)），其中 \(c.drawable) 条可绘、\(c.noStop) 条无可绘站序。"
        } else {
            countsText = ""
        }
        return "数据口径：线路、站序、公里数与车次停站时刻由路路通离线包推导，" + countsText + "纵轴 24:00 之后的时刻表示跨零点次日。运行状态、在途圆点与「模拟晚点」都是本地按时刻表的推算，不是实时列车位置，也没有正晚点或检票口数据。"
    }

    // MARK: 离线回退（本地演示推演）

    private var fallbackSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("本地演示推演 · 离线回退")
                    .font(.appSystem(size: 14, weight: .bold))
                    .foregroundStyle(Theme.gold)
                Text("全国运行图离线包（site/rail_data.js）暂时无法载入，先显示内置的本地演示时刻表（DemoData / DemoEngine），不是真实车次；联网后点上方「刷新数据」或「重试加载」即可切换为全国运行图。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            DemoTimetableFallbackView()
        }
    }
}

// MARK: - 已选列车详情卡

struct RailDetailCard: View {
    let line: RailLine
    let train: RailTrain
    let typeLabel: String
    let nowMin: Double
    let delay: Int
    let onDelay: () -> Void
    let onClear: () -> Void

    var body: some View {
        let stops = RailCalc.stops(for: train, in: line)
        let state = RailCalc.trainState(stops: stops, nowMin: nowMin, delay: delay)
        let dir = RailCalc.direction(for: train)
        let first = stops.first
        let last = stops.last
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("SELECTED SERVICE · 已选列车")
                    .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.0)
                    .foregroundStyle(Theme.gold)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(train.code)
                            .font(.appSystem(size: 28, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.gold)
                        Text("\(typeLabel) · \(dir) · \(line.name)")
                            .font(.appSystem(size: 12, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    if train.rawNo != train.code {
                        Text("原表车次名 \(train.rawNo)（内部时刻变体后缀已合并显示）")
                            .font(.appSystem(size: 10))
                            .foregroundStyle(Theme.textMuted)
                    }
                }

                HStack(alignment: .center, spacing: 6) {
                    Text(first?.station ?? "—")
                        .font(.appSystem(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Image(systemName: "arrow.right")
                        .font(.appSystem(size: 11, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    Text(last?.station ?? "—")
                        .font(.appSystem(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 4)
                    RailStatusPill(state: state)
                }

                if delay > 0 {
                    Text("推演晚点 +\(delay) 分")
                        .font(.appSystem(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .overlay(Capsule().stroke(Theme.orange.opacity(0.40), lineWidth: 1))
                        .fixedSize()
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10, alignment: .leading),
                        GridItem(.flexible(), spacing: 10, alignment: .leading)
                    ],
                    alignment: .leading,
                    spacing: 10
                ) {
                    DemoKV(title: "始发", value: RailCalc.clockLabel(Double(first?.dep ?? 0)))
                    DemoKV(title: "终到", value: RailCalc.clockLabel(Double(last?.arr ?? 0)))
                    DemoKV(title: "停站", value: "\(stops.count) 站")
                    DemoKV(title: "当前推算", value: state.label)
                }

                DemoDelayActions(onDelay: onDelay, onClear: onClear)

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(stops.enumerated()), id: \.offset) { item in
                        stopRow(item.element)
                    }
                }
            }
        }
    }

    private func stopRow(_ stop: RailStop) -> some View {
        let a = stop.arr + delay
        let d = stop.dep + delay
        let label = a == d ? RailCalc.clockLabel(Double(a)) : "\(RailCalc.clockLabel(Double(a))) / \(RailCalc.clockLabel(Double(d)))"
        return HStack(spacing: 8) {
            Circle()
                .fill(Theme.gold.opacity(0.7))
                .frame(width: 5, height: 5)
            Text(stop.station)
                .font(.appSystem(size: 12, weight: .regular))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 6)
            Text(label)
                .font(.appSystem(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 5)
    }
}

struct RailStatusPill: View {
    let state: RailServiceState

    var body: some View {
        Text(state.label)
            .font(.appSystem(size: 11, weight: .semibold))
            .foregroundStyle(state.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(state.color.opacity(0.14)))
            .overlay(Capsule().stroke(state.color.opacity(0.42), lineWidth: 1))
            .fixedSize()
    }
}

// MARK: - 运行图 Canvas（暗色：横轴沿底部为站序，右侧纵轴为时间向下流动）

struct RailDiagramCanvas: View {
    let line: RailLine
    let geometry: RailGeometry
    let delays: [String: Int]
    let selected: String?
    let nowMin: Double
    let contentWidth: CGFloat

    private var scale: CGFloat { max(contentWidth / CGFloat(geometry.W), 0.01) }
    private var canvasHeight: CGFloat { contentWidth * CGFloat(geometry.H / geometry.W) }

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            draw(&context)
        }
        .frame(width: contentWidth, height: canvasHeight)
        .background(RailPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    private func scaledFont(_ design: CGFloat, min minPt: CGFloat) -> CGFloat {
        max(design, minPt / max(scale, 0.0001))
    }

    private func draw(_ context: inout GraphicsContext) {
        let g = geometry
        let W = CGFloat(g.W)
        let H = CGFloat(g.H)
        let padL = CGFloat(g.padL)
        let padT = CGFloat(g.padT)
        let plotW = CGFloat(g.plotW)
        let plotH = CGFloat(g.plotH)
        let plotBottom = CGFloat(g.plotBottom)

        // 画布底 + 绘图区底
        context.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .color(RailPalette.surface))
        let plotRect = CGRect(x: padL, y: padT, width: plotW, height: plotH)
        context.fill(Path(roundedRect: plotRect, cornerRadius: 4), with: .color(RailPalette.plotBg))

        let trains = line.displayTrains
        let nowYRaw = CGFloat(g.yAt(nowMin))
        let nowY = max(padT, min(plotBottom, nowYRaw))

        // 1. 运行线 + 已通过区段遮罩（裁剪在绘图区内）
        var inner = context
        inner.clip(to: Path(CGRect(x: padL, y: padT - 1, width: plotW, height: plotH + 3)))

        var allPath = Path()
        var selectedPath: Path? = nil
        for train in trains {
            let delay = delays[train.code] ?? 0
            let tFirst = Double(train.firstTime + delay)
            let tLast = Double(train.lastTime + delay)
            if tLast < g.t0 || tFirst > g.t1 { continue }
            let siLow = Double(min(train.firstStationIdx, train.lastStationIdx))
            let siHigh = Double(max(train.firstStationIdx, train.lastStationIdx))
            if siHigh < g.sx0 || siLow > g.sx1 { continue }
            let flat = train.flat
            var path = Path()
            var started = false
            var i = 0
            while i + 2 < flat.count {
                let x = CGFloat(g.xAt(Double(flat[i])))
                let ya = CGFloat(g.yAt(Double(flat[i + 1] + delay)))
                if started {
                    path.addLine(to: CGPoint(x: x, y: ya))
                } else {
                    path.move(to: CGPoint(x: x, y: ya))
                    started = true
                }
                let a = flat[i + 1]
                let dp = flat[i + 2]
                if dp != a {
                    path.addLine(to: CGPoint(x: x, y: CGFloat(g.yAt(Double(dp + delay)))))
                }
                i += 3
            }
            if started {
                if let sel = selected, train.code == sel {
                    selectedPath = path
                } else {
                    allPath.addPath(path)
                }
            }
        }

        inner.stroke(
            allPath,
            with: .color(RailPalette.line.opacity(0.78)),
            style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round)
        )
        if let sp = selectedPath {
            var glow = inner
            glow.addFilter(.shadow(color: RailPalette.line.opacity(0.55), radius: 5))
            glow.stroke(sp, with: .color(RailPalette.lineHi), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
        }

        // 已通过区段遮罩（当前时刻以上）
        let veilH = max(0, nowY - padT)
        if veilH > 0 {
            inner.fill(Path(CGRect(x: padL, y: padT, width: plotW, height: veilH)), with: .color(RailPalette.veil))
        }

        // 2. 网格与坐标轴
        drawGrid(&context)

        // 3. 当前时刻层（虚线 + 在途圆点）
        if nowMin >= g.t0 && nowMin <= g.t1 {
            var nowCtx = context
            nowCtx.clip(to: Path(CGRect(x: padL, y: padT - 1, width: plotW, height: plotH + 3)))
            var nowLine = Path()
            nowLine.move(to: CGPoint(x: padL, y: nowY))
            nowLine.addLine(to: CGPoint(x: padL + plotW, y: nowY))
            nowCtx.stroke(nowLine, with: .color(RailPalette.now), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))

            let labelText = "现在 \(RailCalc.clockLabel(nowMin))"
            let labelFont = Font.system(size: scaledFont(10.5, min: 9.5), weight: .semibold, design: .monospaced)
            let lx = CGFloat(g.padR - 6)
            let ly = nowY - 5
            let outline = Text(labelText)
                .font(labelFont)
                .foregroundColor(RailPalette.surface)
            let offsets: [(CGFloat, CGFloat)] = [(-0.8, 0), (0.8, 0), (0, -0.8), (0, 0.8)]
            for offset in offsets {
                nowCtx.draw(outline, at: CGPoint(x: lx + offset.0, y: ly + offset.1), anchor: .trailing)
            }
            let label = Text(labelText)
                .font(labelFont)
                .foregroundColor(RailPalette.now)
            nowCtx.draw(label, at: CGPoint(x: lx, y: ly), anchor: .trailing)

            for train in trains {
                let delay = delays[train.code] ?? 0
                guard let si = RailCalc.stationAtNow(flat: train.flat, nowMin: nowMin, delay: delay) else { continue }
                let x = CGFloat(g.xAt(si))
                if x < padL - 8 || x > padL + plotW + 8 { continue }
                let r: CGFloat = (selected != nil && train.code == selected) ? 5.2 : 3.6
                let dotPath = Path(ellipseIn: CGRect(x: x - r, y: nowY - r, width: r * 2, height: r * 2))
                nowCtx.fill(dotPath, with: .color(RailPalette.dot))
                nowCtx.stroke(dotPath, with: .color(RailPalette.surface), lineWidth: 1.2)
            }
        }
    }

    private func drawGrid(_ context: inout GraphicsContext) {
        let g = geometry
        let padL = CGFloat(g.padL)
        let padT = CGFloat(g.padT)
        let plotW = CGFloat(g.plotW)
        let plotBottom = CGFloat(g.plotBottom)
        let n = g.n
        let stationFont = scaledFont(11.5, min: 9.5)
        let axisFont = scaledFont(11, min: 8.5)

        let from = max(0, Int(floor(g.sx0)))
        let to = min(n - 1, Int(ceil(g.sx1)))
        let perLabel = max(5, Int(floor(Double(plotW) / (g.narrow ? 44.0 : 58.0))))
        let labelEvery = max(1, Int(ceil((g.sx1 - g.sx0 + 1) / Double(perLabel))))
        if from <= to {
            for i in from...to {
                let x = CGFloat(g.xAt(Double(i)))
                var vertical = Path()
                vertical.move(to: CGPoint(x: x, y: padT))
                vertical.addLine(to: CGPoint(x: x, y: plotBottom))
                context.stroke(vertical, with: .color(RailPalette.grid), lineWidth: 1)

                var tick = Path()
                tick.move(to: CGPoint(x: x, y: plotBottom))
                tick.addLine(to: CGPoint(x: x, y: plotBottom + 4))
                context.stroke(tick, with: .color(RailPalette.grid), lineWidth: 1)

                if i % labelEvery == 0 || i == n - 1 {
                    let name = (i >= 0 && i < line.stations.count) ? line.stations[i] : ""
                    if !name.isEmpty {
                        let anchor: UnitPoint = i == 0 ? .topLeading : (i == n - 1 ? .topTrailing : .top)
                        let text = Text(name)
                            .font(.appSystem(size: stationFont, weight: .medium))
                            .foregroundColor(RailPalette.label)
                        context.draw(text, at: CGPoint(x: x, y: plotBottom + 6), anchor: anchor)
                    }
                }
            }
        }

        let spanT = g.t1 - g.t0
        let rawStep = spanT / (g.narrow ? 7.0 : 9.0)
        let choices: [Double] = [10, 15, 20, 30, 60, 120, 180, 240, 360, 480, 720]
        let step = choices.first(where: { $0 >= rawStep }) ?? 720
        var t = ceil(g.t0 / step) * step
        while t <= g.t1 + 0.001 {
            let y = CGFloat(g.yAt(t))
            var horizontal = Path()
            horizontal.move(to: CGPoint(x: padL, y: y))
            horizontal.addLine(to: CGPoint(x: padL + plotW, y: y))
            context.stroke(horizontal, with: .color(RailPalette.grid), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
            let text = Text(RailCalc.axisClock(t))
                .font(.appSystem(size: axisFont, weight: .regular, design: .monospaced))
                .foregroundColor(RailPalette.label)
            context.draw(text, at: CGPoint(x: padL + plotW + CGFloat(g.narrow ? 5 : 8), y: y), anchor: .leading)
            t += step
        }
    }
}

// MARK: - 线路选择 Sheet

struct RailLinePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let lines: [RailLine]
    let typeLabels: [String: String]
    let currentName: String
    let onSelect: (String) -> Void

    private enum Filter: String, CaseIterable, Identifiable {
        case all, high, normal, drawable
        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "全部"
            case .high: return "高速"
            case .normal: return "普速"
            case .drawable: return "可绘"
            }
        }
    }

    @State private var query = ""
    @State private var filter: Filter = .all

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredLines: [RailLine] {
        let q = trimmedQuery
        return lines.filter { line in
            switch filter {
            case .all: break
            case .high: if line.type != "high" { return false }
            case .normal: if line.type != "normal" { return false }
            case .drawable: if !line.isDrawable { return false }
            }
            if q.isEmpty { return true }
            if line.name.localizedCaseInsensitiveContains(q) { return true }
            return line.stations.contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }
    }

    private func count(for f: Filter) -> Int {
        switch f {
        case .all: return lines.count
        case .high: return lines.filter { $0.type == "high" }.count
        case .normal: return lines.filter { $0.type == "normal" }.count
        case .drawable: return lines.filter { $0.isDrawable }.count
        }
    }

    private func typeLabel(_ t: String) -> String {
        if let v = typeLabels[t], !v.isEmpty { return v }
        switch t {
        case "high": return "高速"
        case "normal": return "普速"
        case "mixed": return "普高共线"
        default: return t
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                VStack(spacing: 10) {
                    filterBar
                    searchBar
                    resultHeader
                    resultList
                    footerBar
                }
                .padding(.top, 8)
            }
            .navigationTitle("选择线路")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("关闭")
                            .font(.appSystem(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                }
            }
            .toolbarBackground(Theme.panel, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { f in
                    let active = f == filter
                    Button {
                        filter = f
                    } label: {
                        Text("\(f.title) \(count(for: f))")
                            .font(.appSystem(size: 12, weight: .semibold))
                            .foregroundStyle(active ? Theme.goldSoft : Theme.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: active ? .selected : .neutral))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 1)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.appSystem(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
            TextField("搜线名或站名，如 京沪 / 北京南", text: $query)
                .font(.appSystem(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.appSystem(size: 14))
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .liquidGlass(tone: .neutral)
        .padding(.horizontal, 16)
    }

    private var resultHeader: some View {
        HStack {
            Text(trimmedQuery.isEmpty ? "\(filter.title)线路 \(filteredLines.count) 条" : "搜索「\(trimmedQuery)」：命中 \(filteredLines.count) 条")
                .font(.appSystem(size: 11, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private var resultList: some View {
        let results = filteredLines
        let maxRows = 160
        return ScrollView {
            LazyVStack(spacing: 8) {
                if results.isEmpty {
                    Text(trimmedQuery.isEmpty ? "该类别暂无线路。" : "没有找到名称或站名包含「\(trimmedQuery)」的线路。试试换一个关键字。")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 16)
                } else {
                    ForEach(Array(results.prefix(maxRows))) { line in
                        row(line)
                    }
                    if results.count > maxRows {
                        Text("仅显示前 \(maxRows) 条，请输入关键字缩小范围")
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textMuted)
                            .padding(.vertical, 8)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private var footerBar: some View {
        let high = lines.filter { $0.type == "high" }.count
        let normal = lines.filter { $0.type == "normal" }.count
        let mixed = lines.filter { $0.type == "mixed" }.count
        let drawable = lines.filter { $0.isDrawable }.count
        return Text("共 \(lines.count) 条线路：高速铁路 \(high) 条、普速铁路 \(normal) 条、普高共线 \(mixed) 条 · 其中 \(drawable) 条可绘")
            .font(.appSystem(size: 10))
            .foregroundStyle(Theme.textMuted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
    }

    private func row(_ line: RailLine) -> some View {
        let active = line.name == currentName
        return Button {
            onSelect(line.name)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(line.name)
                        .font(.appSystem(size: 14, weight: .semibold))
                        .foregroundStyle(active ? Theme.goldSoft : Theme.textPrimary)
                        .lineLimit(1)
                    if active {
                        Text("当前")
                            .font(.appSystem(size: 9, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .overlay(Capsule().stroke(Theme.gold.opacity(0.5), lineWidth: 1))
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 5) {
                    Text(typeLabel(line.type))
                        .font(.appSystem(size: 10, weight: .medium))
                        .foregroundStyle(Theme.textMuted)
                    Text("·")
                        .font(.appSystem(size: 10))
                        .foregroundStyle(Theme.textMuted)
                    Text("\(line.km) km · \(line.stationCount) 站")
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                    Text(line.isDrawable ? "\(line.displayTrains.count) 列可绘" : "暂无可绘车次")
                        .font(.appSystem(size: 11, weight: .medium))
                        .foregroundStyle(line.isDrawable ? Theme.gold : Theme.textMuted)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Theme.gold.opacity(0.10) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(active ? Theme.borderStrong : Theme.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
