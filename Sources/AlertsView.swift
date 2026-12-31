import SwiftUI
import Combine

// MARK: - 05 列车预警（对齐 http://39.106.52.177:4310/#/alerts）
// 本机坐标（CoreLocation，点击后定位一次 / 手动开启后台监测，仅内存）→
// 与全国离线时刻 + OSM 近似站坐标（缺站按站序估算补全）估算的在途列车位置做
// haversine 直线距离筛选（≤ warnKm + 1e-9），按线路分组展示；全部为估算，非实测、非实时、非官方。

struct AlertsView: View {
    @EnvironmentObject private var alerts: AlertsStore
    @State private var customText: String = "5"
    @State private var customMessage: String = AlertsView.defaultWarnMessage
    @FocusState private var customFocused: Bool

    static let defaultWarnMessage = "范围 0.5–100 km，步长 0.5；输入后按回车或移开焦点确认"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            dataStatusBar
            locationPanel
            monitorPanel
            thresholdPanel
            resultsSection
            satellitePanel
            boundarySection
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 120)
        .frame(maxWidth: Theme.contentMaxWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
        .onAppear {
            alerts.activate()
            customText = AlertsStore.warnText(alerts.warnKm)
        }
        .onChange(of: alerts.warnKm) { _, newValue in
            if !customFocused {
                customText = AlertsStore.warnText(newValue)
            }
        }
    }

    // MARK: - 离线数据状态条

    private var dataStatusBar: some View {
        Panel(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    MicroBadge(text: "预警估算 · 最多 \(alerts.warnText) km", color: Theme.gold)
                    if alerts.geoIsRefreshing || alerts.railIsRefreshing {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Theme.gold)
                    }
                    Spacer(minLength: 4)
                    Button {
                        alerts.refreshGeo()
                    } label: {
                        Text("刷新站坐标")
                            .font(.appSystem(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                    .disabled(alerts.geoIsRefreshing)
                    Button {
                        alerts.refreshRail()
                    } label: {
                        Text("刷新线路")
                            .font(.appSystem(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                    .disabled(alerts.railIsRefreshing)
                }
                Text(dataSummaryText)
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let line = dataErrorLine {
                    Text(line)
                        .font(.appSystem(size: 11, weight: .medium))
                        .foregroundStyle(Theme.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var dataSummaryText: String {
        var geoPart: String
        switch alerts.geoStatus {
        case .ready:
            geoPart = "站坐标 \(alerts.geoStationCount) 站（\(alerts.geoLoadedFromCache ? "本地缓存" : "本次在线拉取")）"
        case .loading, .idle:
            geoPart = "站坐标加载中…"
        case .failed:
            geoPart = "站坐标未就绪"
        }
        var railPart: String
        switch alerts.railStatus {
        case .ready:
            railPart = "线路 \(alerts.lineCount) 条 / \(alerts.trainRowCount) 显示车次（\(alerts.railLoadedFromCache ? "本地缓存" : "本次在线拉取")）"
        case .loading, .idle:
            railPart = "线路加载中…"
        case .failed:
            railPart = "线路未就绪"
        }
        return "离线数据：\(geoPart) · \(railPart) · 均为路路通 / OSM 离线估算"
    }

    private var dataErrorLine: String? {
        if case .failed(let message) = alerts.geoStatus { return "站坐标加载失败：\(message)" }
        if let err = alerts.geoLastError, alerts.geoStatus == .ready { return "站坐标刷新失败（保留旧缓存）：\(err)" }
        if case .failed(let message) = alerts.railStatus { return "线路数据加载失败：\(message)" }
        if let err = alerts.railLastError, alerts.railStatus == .ready { return "线路数据刷新失败（保留旧缓存）：\(err)" }
        return nil
    }

    // MARK: - 本机坐标（设备软件定位）

    private var locationPanel: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                kicker("SOFTWARE GEOLOCATION · CLICK ONLY · MEMORY ONLY")
                Text("本机坐标（设备软件定位）")
                    .font(.appSystem(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("只在点击后请求一次设备软件定位（CoreLocation，使用期间授权，12 秒超时）；不自动请求、不在后台定位。坐标只存在本页内存，不写入任何存档，离开「05 列车预警」或点「清除定位」立即清空（开启后台监测除外）。")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button {
                        alerts.requestLocationOnce()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: alerts.locStatus == .requesting ? "location.circle" : "location.fill")
                                .font(.appSystem(size: 12, weight: .semibold))
                            Text(locationButtonTitle)
                                .font(.appSystem(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(Theme.goldSoft)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .primary))
                    .disabled(alerts.locStatus == .requesting)

                    if alerts.locStatus == .ok || alerts.locLat != nil || alerts.locStatus == .requesting {
                        Button {
                            customFocused = false
                            alerts.clearLocation()
                        } label: {
                            Text("清除定位")
                                .font(.appSystem(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .neutral))
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 5) {
                    Text(alerts.locStatus.label)
                        .font(.appSystem(size: 12, weight: .bold))
                        .foregroundStyle(locationStatusColor)
                    Text("· \(alerts.locMessage)")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if alerts.locStatus == .ok, let lat = alerts.locLat, let lon = alerts.locLon {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 10, alignment: .leading),
                            GridItem(.flexible(), spacing: 10, alignment: .leading)
                        ],
                        alignment: .leading, spacing: 8
                    ) {
                        DemoKV(title: "本机坐标（设备软件定位）", value: String(format: "%.5f, %.5f", lat, lon))
                        DemoKV(title: "设备返回精度", value: alerts.accuracyText)
                        DemoKV(title: "取得时间（北京时间）", value: alerts.locTimeText)
                        DemoKV(title: "定位来源", value: alerts.locationSourceLabel)
                    }
                }

                Text("这是设备软件定位（系统 / 网络定位，精度取决于设备与环境，可能误差数百米到数公里）；不是官方定位，也不代表你所在的车站。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var locationButtonTitle: String {
        if alerts.locStatus == .requesting { return "定位中…" }
        if alerts.locStatus == .ok { return "重新获取软件定位" }
        return "获取软件定位"
    }

    private var locationStatusColor: Color {
        switch alerts.locStatus {
        case .ok: return Theme.green
        case .requesting: return Theme.gold
        case .denied, .timeout, .unavailable, .error: return Theme.red
        case .idle: return Theme.textPrimary
        }
    }

    // MARK: - 后台预警通知

    private var monitorPanel: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        kicker("BACKGROUND ALERT NOTIFICATION")
                        Text("后台预警通知")
                            .font(.appSystem(size: 20, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 6)
                    MicroBadge(text: monitorBadgeText, color: alerts.monitorRunning ? Theme.green : Theme.gray)
                }

                Toggle(isOn: Binding(
                    get: { alerts.monitorEnabled },
                    set: { alerts.setMonitorEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("后台预警监测")
                            .font(.appSystem(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("默认关闭。开启后请求「使用期间」定位授权与本地通知授权，由系统持续定位并在阈值内出现命中列车时发本地通知（尽力而为，不保证锁屏 / 灵动岛展示）。")
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(SwitchToggleStyle(tint: Theme.gold))

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10, alignment: .leading),
                        GridItem(.flexible(), spacing: 10, alignment: .leading)
                    ],
                    alignment: .leading, spacing: 8
                ) {
                    DemoKV(title: "运行状态", value: alerts.monitorStatusText)
                    DemoKV(title: "定位权限", value: alerts.locationPermissionText)
                    DemoKV(title: "通知权限 / 显示", value: alerts.notificationPermissionText)
                    DemoKV(title: "本次定位提供者", value: alerts.locStatus == .ok ? alerts.locationSourceLabel : "—")
                }

                Text("合法边界：后台定位依赖定位（使用期间）+ 通知权限与系统后台定位策略；不申请「始终允许」后台定位权限，不接入厂商私有 SDK，不保证锁屏或灵动岛展示。本页与通知只给离线估算摘要，非实时、非官方。坐标仅内存，不写存档；拒绝通知仍可能后台监测（届时无通知可显示），拒绝定位则不会启动。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var monitorBadgeText: String {
        if alerts.monitorRunning { return "已开启" }
        if alerts.monitorEnabled { return "等待中" }
        return "已关闭"
    }

    // MARK: - 预警阈值

    private var thresholdPanel: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                kicker("THRESHOLD · 0.5–100 KM · STEP 0.5")
                Text("预警阈值")
                    .font(.appSystem(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("按「本机软件定位 ↔ 估算列车位置」的 haversine 直线距离筛选：≤ 阈值入列（含恰好等于边界），＞ 阈值移出，按距离升序。默认 5 km；只把阈值偏好保存在本机（stationscreen.alerts.warnKm），不保存任何定位坐标。")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    ForEach([1.0, 5.0, 10.0, 20.0], id: \.self) { value in
                        FilterChip(
                            title: "\(Int(value)) km",
                            selected: abs(alerts.warnKm - value) < 0.001
                        ) {
                            applyPreset(value)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Text("自定义阈值")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                    TextField("5", text: $customText)
                        .font(.appSystem(size: 14, weight: .semibold, design: .monospaced))
                        .keyboardType(.decimalPad)
                        .focused($customFocused)
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.center)
                        .frame(width: 72)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Theme.panelRaised)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Theme.border, lineWidth: 1)
                        )
                        .onChange(of: customText) { _, newValue in
                            handleCustomTyping(newValue)
                        }
                        .onSubmit {
                            commitCustomInput()
                        }
                    Text("km")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                    Text("范围 0.5–100 km，步长 0.5")
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textMuted)
                }
                .onChange(of: customFocused) { _, focused in
                    if !focused { commitCustomInput() }
                }

                Text(customMessage)
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func applyPreset(_ value: Double) {
        customFocused = false
        let note = alerts.setWarnKm(value, preset: value)
        customText = AlertsStore.warnText(value)
        customMessage = note
    }

    private func handleCustomTyping(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            customMessage = "请输入 0.5–100 之间的数字；当前生效阈值不变，失焦或回车后恢复为当前值。"
            return
        }
        guard let value = Double(trimmed), value.isFinite else {
            customMessage = "不是有效数字；当前生效阈值不变，失焦或回车后恢复为当前值。"
            return
        }
        if value < 0.5 || value > 100 {
            customMessage = "超出范围 0.5–100 km；当前生效阈值不变，失焦或回车后恢复为当前值。"
            return
        }
        let normalized = AlertsStore.normalizeWarnKm(value)
        if abs(normalized - alerts.warnKm) > 1e-9 {
            alerts.setWarnKm(value)
        }
        customMessage = abs(normalized - value) > 1e-9
            ? "已按 \(AlertsStore.warnText(normalized)) km 就地重算（回车 / 失焦后规整为 \(AlertsStore.warnText(normalized))）。"
            : "已按 \(AlertsStore.warnText(normalized)) km 就地重算。"
    }

    private func commitCustomInput() {
        let trimmed = customText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let w = alerts.warnText
            customText = w
            customMessage = "阈值不能为空，已恢复为当前生效的 \(w) km。"
            return
        }
        guard let value = Double(trimmed), value.isFinite else {
            let w = alerts.warnText
            customText = w
            customMessage = "「\(trimmed)」不是有效数字，已恢复为当前生效的 \(w) km。"
            return
        }
        let note = alerts.setWarnKm(value)
        customText = AlertsStore.warnText(alerts.warnKm)
        customMessage = note
    }

    // MARK: - 结果区

    @ViewBuilder
    private var resultsSection: some View {
        if !alerts.dataReady {
            dataNoticeCard
        } else if alerts.locStatus != .ok || alerts.locLat == nil {
            waitingCard
        } else if let scan = alerts.scanResult {
            if scan.hits.isEmpty {
                noHitsCard(scan)
            } else {
                hitListSection(scan)
            }
        } else {
            Panel(padding: 14) {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.gold)
                    Text("正在按当前北京时间逐线插值扫描…")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private var dataNoticeCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                kicker("ALERT LIST · LOADING DATA")
                Text("离线数据尚未就绪")
                    .font(.appSystem(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.gold)
                    Text(dataSummaryText)
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let line = dataErrorLine {
                    Text(line)
                        .font(.appSystem(size: 12, weight: .medium))
                        .foregroundStyle(Theme.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("需要 rail_data.js（全国线路站序与时刻）与 rail_geo_data.js（OSM 近似站坐标）均加载完成；可在上方「刷新站坐标 / 刷新线路」重试。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var waitingCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        kicker("ALERT LIST · WAITING FOR LOCATION")
                        Text("尚未定位，暂无预警结果")
                            .font(.appSystem(size: 20, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 6)
                    Text("00")
                        .font(.appSystem(size: 32, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                }
                Text("页内预警需要你主动点击上方「获取软件定位」才会计算。未定位时不读取位置、不推算车次，也不会用任何演示站坐标代替。")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                AlertStatsGrid(
                    stats: nil, linesText: "\(alerts.lineCount)", rowsText: "\(alerts.trainRowCount)",
                    nearestText: "—（未定位）", nearestDetail: nil
                )

                Text("全国离线数据已就绪（\(alerts.lineCount) 条线路 / 原表 \(alerts.rawTrainRowCount) 条车次行，合并同一车次的时刻变体后 \(alerts.trainRowCount) 个显示车次）；取得设备软件定位后，会按当前北京时间逐线插值并筛选 ≤ \(alerts.warnText) km 的估算车次。没有坐标就没有“距你多远”，最近距离显示为「—」。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func nearestValueText(_ scan: AlertScanResult) -> String {
        guard let nearest = scan.nearest else { return "—（无可估算车次）" }
        let base = "\(nearest.trainNo) 次 · \(nearest.lineName) · \(String(format: "%.2f", nearest.distanceKm)) km"
        if nearest.distanceKm <= scan.warnKm + 1e-9 {
            return base + "（已入列）"
        }
        return base + "（高于 \(AlertsStore.warnText(scan.warnKm)) km 阈值，未入列）"
    }

    private func noHitsCard(_ scan: AlertScanResult) -> some View {
        let s = scan.stats
        return Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        kicker("ALERT LIST · NO HITS ≤ \(AlertsStore.warnText(scan.warnKm)) KM")
                        Text("阈值 \(AlertsStore.warnText(scan.warnKm)) km 内暂无预警列车")
                            .font(.appSystem(size: 20, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 6)
                    Text("00")
                        .font(.appSystem(size: 32, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                }
                Text("按当前北京时间 \(AlertsGeo.bjClockText(scan.nowMs)) 对全国离线时刻扫描：在途（计划）\(s.inTransit) 行、可估算 \(s.estimable) 个（其中 \(s.estimatedCoordRows) 个用到按站序估算补全的站坐标）、仍缺坐标跳过 \(s.missingCoord) 行；缺站坐标按线路站序估算补全 \(s.estimatedStations) 站（插值 / 外推 / 贴靠），仍无法估算 \(s.missingStations) 站；同车次号已按距离最近去重（去重后 \(s.uniqueTrains) 个）。")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                AlertStatsGrid(
                    stats: s, linesText: "\(s.lines)", rowsText: "\(s.trainRows)",
                    nearestText: nearestValueText(scan), nearestDetail: nil
                )

                let footer: String = {
                    if let nearest = scan.nearest {
                        return "最近可估算车次：\(nearest.trainNo) 次 · \(nearest.lineName) · \(String(format: "%.2f", nearest.distanceKm)) km（高于 \(AlertsStore.warnText(scan.warnKm)) km 阈值，未入列）。"
                    }
                    return "当前北京时间没有可估算的在途车次（停站 / 运行段两端站都需要已知或按站序估算补全的坐标）。"
                }()
                Text(footer + "调度调整、临时停运、加开列车都不会反映在这份离线数据里；可放低阈值或稍后重试，但结果始终是估算。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func hitListSection(_ scan: AlertScanResult) -> some View {
        let s = scan.stats
        let groupCount = scan.lineGroups.count
        let hitCount = scan.hits.count
        return VStack(alignment: .leading, spacing: 10) {
            Panel(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            kicker("ALERT LIST · ≤ \(AlertsStore.warnText(scan.warnKm)) KM · \(groupCount) 条线路 · \(hitCount) 趟")
                            Text("距你 ≤ \(AlertsStore.warnText(scan.warnKm)) km 的在途估算列车")
                                .font(.appSystem(size: 20, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        Spacer(minLength: 6)
                        Text(String(format: "%02d", min(99, hitCount)))
                            .font(.appSystem(size: 32, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.gold)
                    }
                    Text("先列离你最近的铁路（线路），再按各线最近一趟的 haversine 直线距离依次列出；阈值 \(AlertsStore.warnText(scan.warnKm)) km 内的多条线路全部显示各自线路信息（含恰好等于边界），超过阈值移出。北京时间 \(AlertsGeo.bjClockText(scan.nowMs)) · 同车次号取距离最近的一条。")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    AlertStatsGrid(
                        stats: s, linesText: "\(s.lines)", rowsText: "\(s.trainRows)",
                        nearestText: nearestValueText(scan), nearestDetail: nil
                    )
                }
            }

            ForEach(scan.lineGroups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.rank == 1 ? "最近铁路 · 优先展示" : "线路 \(group.rank)")
                            .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(1.0)
                            .foregroundStyle(group.rank == 1 ? Theme.gold : Theme.textMuted)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(group.lineName)
                                .font(.appSystem(size: 16, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            TypeBadge(text: alertsTypeLabel(group.lineType))
                            Spacer(minLength: 4)
                            Text("\(group.positions.count) 趟 · 最近 \(String(format: "%.2f", group.minDistanceKm)) km")
                                .font(.appSystem(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    ForEach(group.positions) { p in
                        AlertCardView(
                            position: p, warnKm: scan.warnKm, nowMs: scan.nowMs,
                            isFocused: alerts.focusTrainNo == p.trainNo,
                            onTap: { alerts.setFocus(alerts.focusTrainNo == p.trainNo ? nil : p.trainNo) }
                        )
                    }
                }
            }
        }
    }

    private func alertsTypeLabel(_ type: String) -> String {
        switch type {
        case "high": return "高速"
        case "normal": return "普速"
        case "mixed": return "普高共线"
        default: return type.isEmpty ? "线路" : type
        }
    }

    // MARK: - 预警卫星图

    private var satellitePanel: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        kicker("ALERT SATELLITE · APPROXIMATE · NOT LIVE")
                        Text("预警卫星图 · 估算位置")
                            .font(.appSystem(size: 20, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 6)
                    MicroBadge(text: "估算 · 非实时", color: Theme.gold)
                }

                Text(satelliteIntroText)
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let p = alerts.prepared {
                    Text("全国 \(p.lineCount) 条线路中可画 \(p.drawableLines) 条：已知近似站坐标 \(p.knownStations) 站，缺站坐标按线路站序估算补全 \(p.estimatedStations) 站（插值 \(p.interpolateStations) / 外推 \(p.extrapolateStations) / 贴靠 \(p.anchorStations)），仍无法估算 \(p.missingStations) 站 / \(p.missingLines) 条线（整线无已知坐标或越界）不绘制。估算非实测、非官方。")
                        .font(.appSystem(size: 11))
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let scene = alerts.scene, let prepared = alerts.prepared, alerts.locStatus == .ok {
                    AlertsSatelliteMapView(
                        scene: scene,
                        networkLines: prepared.lines,
                        mapHeight: 360,
                        focusTrainNo: alerts.focusTrainNo,
                        onSelect: { id in
                            alerts.setFocus(alerts.focusTrainNo == id ? nil : id)
                        }
                    )
                    Text(scene.note)
                        .font(.appSystem(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    AlertSatelliteLegend(showOutside: scene.outsideOnly)
                } else if alerts.locStatus == .ok && alerts.dataReady {
                    Text(alerts.scanResult != nil
                         ? "当前没有可估算的在途列车位置，无法绘制卫星图上的列车点。"
                         : "正在按当前北京时间扫描可估算的在途列车位置…")
                        .font(.appSystem(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("与列表同一次定位、同一份扫描；点只表示计划时刻插值的大概位置；全国线以 OSM 近似站坐标为锚点，缺站按站序估算补全；支持单指拖动、双指缩放、＋ / － / 全览，每秒只更新估算覆盖层且不重置用户视图。点估算列车点可在图内聚焦该车次；底图 Esri World Imagery 需联网，离线时明示降级；坐标只在内存，不读取传感器，不写存档。")
                    .font(.appSystem(size: 11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var satelliteIntroText: String {
        if alerts.locStatus != .ok || alerts.locLat == nil {
            return "尚未取得设备软件定位。定位前不绘制用户点，也不显示任何“附近的列车”；只有主动点击「获取软件定位」后，才会把阈值内的估算列车位置画到卫星图上。"
        }
        if !alerts.dataReady {
            return "正在加载离线线路与站坐标；就绪后会在卫星图上绘制阈值圆、全国铁路线虚拟示意与估算列车点。"
        }
        guard let scene = alerts.scene else {
            return "尚未取得可估算的在途列车位置。"
        }
        if scene.outsideOnly {
            return "底图 Esri World Imagery（需联网）＋ 全国铁路线虚拟示意（OSM 近似站坐标，缺站按站序估算补全）＋ 阈值圆与估算点，均为估算。阈值 \(AlertsStore.warnText(scene.warnKm)) km 内暂无命中，图中仅以空心点显示阈值外最近的可估算车次。"
        }
        return "底图 Esri World Imagery（需联网）＋ 全国铁路线虚拟示意（OSM 近似站坐标，缺站按站序估算补全）＋ 阈值圆、命中点与估算区间连线，均为估算。阈值 \(AlertsStore.warnText(scene.warnKm)) km 内命中 \(scene.totalHits) 个车次，图上最多显示 80 个（焦点/最近优先）。"
    }

    // MARK: - 诚实边界（网页原文 7 条，第 ⑤ 条按 iOS 原生能力如实调整）

    private var boundarySection: some View {
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                kicker("HONEST BOUNDARIES · 诚实边界")
                boundaryLine("①", "时刻来自路路通离线包，没有开行日期校验，不代表当日实际开行，也不反映临时停运 / 加开 / 调度调整；")
                boundaryLine("②", "已知站坐标来自 OSM 公开近似数据（@railroute-ts/china，ODbL-1.0），不是精确线路走向；")
                boundaryLine("③", "本机坐标是设备软件定位（需授权、可能误差数百米到数公里），不是官方定位；")
                boundaryLine("④", "已知近似站坐标来自 OSM，缺站坐标按线路站序估算补全（两已知站之间线性插值 / 首尾沿最近两个已知站方向线性外推 / 仅 1 个已知坐标的线路贴靠该点；整条线路无已知坐标或外推越界的不估算），估算非实测、非官方；列车位置、速度、里程、区间均为按当前北京时间（\(AlertsGeo.bjClockText(alerts.lastScanAtMs > 0 ? alerts.lastScanAtMs : Date().timeIntervalSince1970 * 1000))）线性插值估算，不是实时列车位置，非官方、非保证；")
                boundaryLine("⑤", "本页仅在你点击后定位一次（或手动开启后台监测），不自动请求；iOS 原生版后台监测依赖「使用期间」定位授权与系统后台定位策略，尽力通过本地通知提醒，不保证锁屏 / 灵动岛展示，不发送远程推送；拒绝通知仍可能后台监测（届时无通知可显示），拒绝定位则不会启动；系统强停应用或回收则停止；")
                boundaryLine("⑥", "机车 / 车底、配属离线数据无字段，显示「—」，不编造；")
                boundaryLine("⑦", "预警卫星图：底图来自 Esri World Imagery 公开影像（需联网，离线会明示降级）；图上叠加全国铁路线虚拟示意（按路路通线路站序连站，已知坐标来自 OSM，缺站坐标按与 04 相同的站序估算补全，非实测轨迹、非官方）、用户主动授权后的设备软件定位点、阈值圆、命中列车点与估算区间连线；支持单指拖动、双指缩放与按钮缩放，逐秒刷新只更新覆盖层且不重置用户视图。用户点只存在本页内存，点线圆均按计划时刻与近似 / 估算站坐标推算，不是实时列车定位、不是官方调度范围；未定位时不画用户点、不画任何列车。")
            }
        }
    }

    private func boundaryLine(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(number)
                .font(.appSystem(size: 11, weight: .semibold))
                .foregroundStyle(Theme.gold)
            Text(text)
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func kicker(_ text: String) -> some View {
        Text(text)
            .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
            .tracking(1.1)
            .foregroundStyle(Theme.gold)
    }
}

// MARK: - 10 项统计网格（顺序固定，与网页端一致）

struct AlertStatsGrid: View {
    let stats: AlertScanStats?
    let linesText: String
    let rowsText: String
    let nearestText: String
    let nearestDetail: String?

    private var items: [(label: String, value: String, wide: Bool)] {
        if let s = stats {
            return [
                ("扫描线路", linesText, false),
                ("车次（去重显示）", rowsText, false),
                ("在途（计划）", "\(s.inTransit)", false),
                ("可估算车次行", "\(s.estimable)", false),
                ("其中用估算站坐标", "\(s.estimatedCoordRows)", false),
                ("缺坐标仍跳过（无法估算）", "\(s.missingCoord)", false),
                ("估算补全站", "\(s.estimatedStations)", false),
                ("无法估算站（整线无锚或越界）", "\(s.missingStations)", false),
                ("同车次去重后", "\(s.uniqueTrains)", false),
                ("最近可估算车次（直线距离）", nearestText, true)
            ]
        }
        return [
            ("扫描线路", linesText, false),
            ("车次（去重显示）", rowsText, false),
            ("在途（计划）", "—", false),
            ("可估算车次行", "—", false),
            ("其中用估算站坐标", "—", false),
            ("缺坐标仍跳过（无法估算）", "—", false),
            ("估算补全站", "—", false),
            ("无法估算站（整线无锚或越界）", "—", false),
            ("同车次去重后", "—", false),
            ("最近可估算车次（直线距离）", nearestText, true)
        ]
    }

    private let columns = [
        GridItem(.flexible(), spacing: 10, alignment: .leading),
        GridItem(.flexible(), spacing: 10, alignment: .leading)
    ]

    var body: some View {
        let list = items
        let regular = Array(list.prefix(9))
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(Array(regular.enumerated()), id: \.offset) { _, item in
                    cell(item.label, item.value)
                }
            }
            if let last = list.last {
                cell(last.label, last.value)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.panelRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border.opacity(0.7), lineWidth: 1)
        )
    }

    private func cell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(.appSystem(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 命中车次卡片（9 项 KV + 估算 · 非实时徽章）

struct AlertCardView: View {
    let position: AlertPosition
    let warnKm: Double
    let nowMs: Double
    let isFocused: Bool
    let onTap: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 10, alignment: .leading),
        GridItem(.flexible(), spacing: 10, alignment: .leading)
    ]

    var body: some View {
        let dir = AlertsGeo.directionInfo(position.trainNo)
        let isDwell = position.phase == "dwell"
        let speed = AlertsGeo.speedKmh(
            fromPhase: position.phase, fromDep: position.fromDep, toArr: position.toArr,
            fromCoord: position.fromCoord, toCoord: position.toCoord
        )
        let speedText: String = {
            guard let speed else { return "—" }
            return "\(Int(speed.rounded())) km/h（估算\(isDwell ? " · 停站" : "")）"
        }()
        let coordText: String = {
            let base = AlertsGeo.dmsText(position.lat, position.lon)
            if position.coordEstimated {
                return base + "（\(position.estimateMethod.label)，非实测）"
            }
            return base
        }()
        let whereText = isDwell ? "\(position.stationName) 站" : "\(position.fromName) → \(position.toName)"
        let planText = isDwell
            ? "\(AlertsGeo.clockLabel(Double(position.arr)))–\(AlertsGeo.clockLabel(Double(position.dep)))"
            : "\(AlertsGeo.clockLabel(Double(position.fromDep))) → \(AlertsGeo.clockLabel(Double(position.toArr)))"
        let phaseText = isDwell ? "停站中" : "运行中 \(Int((position.progress * 100).rounded()))%"

        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "tram.fill")
                            .font(.appSystem(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.gold)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.gold.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Text(position.trainNo)
                                    .font(.appSystem(size: 20, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.gold)
                                Text("次")
                                    .font(.appSystem(size: 11))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Text("\(dir.label)\(dir.arrow) · \(position.lineName)")
                                .font(.appSystem(size: 11, weight: .medium))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 3) {
                        MicroBadge(text: "估算 · 非实时", color: Theme.gold)
                        Text("北京时间 \(AlertsGeo.bjClockText(nowMs))")
                            .font(.appSystem(size: 9, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("距你 \(String(format: "%.2f", position.distanceKm)) km")
                            .font(.appSystem(size: 15, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("预警阈值 \(AlertsStore.warnText(warnKm)) km")
                            .font(.appSystem(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer(minLength: 0)
                    }
                    Text("haversine 直线距离（非铁路线路里程）· \(dir.hint)")
                        .font(.appSystem(size: 10))
                        .foregroundStyle(Theme.textMuted)
                }

                Rectangle()
                    .fill(Theme.border)
                    .frame(height: 1)

                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    kv("机车 / 车底", "—")
                    kv("配属", "—")
                    kv("估算速度", speedText)
                    kv("估算里程", "—")
                    kv("路线", position.lineName)
                    kv("估算坐标", coordText)
                    kv("区间", whereText)
                    kv("计划时刻", planText)
                    kv("停站状态", phaseText)
                }

                Text("路路通离线时刻无开行日期校验，不代表当日实际开行；已知站坐标为 OSM 近似（ODbL），缺站坐标按线路站序估算补全（估算非实测、非官方）。位置 / 速度均为按计划时刻的估算，不是实时列车位置；非官方、非保证。iOS 独立版仅本地低打扰通知（尽力而为），不发送远程推送。")
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .stroke(isFocused ? Theme.gold.opacity(0.85) : Color.clear, lineWidth: 1.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .onTapGesture { onTap() }
        .accessibilityHint("点击可在预警卫星图中聚焦该车次")
    }

    private func kv(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
            Text(value)
                .font(.appSystem(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 图例（6 项）

struct AlertSatelliteLegend: View {
    let showOutside: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            row(symbol: {
                Rectangle().fill(Theme.gold.opacity(0.75)).frame(width: 16, height: 2)
            }, title: "全国铁路线", desc: "缺站按站序估算补全；虚拟示意，非实测轨迹")
            row(symbol: {
                ZStack {
                    Circle().fill(Theme.blue.opacity(0.25)).frame(width: 14, height: 14)
                    Circle().fill(Theme.blue).frame(width: 8, height: 8)
                    Circle().fill(Color.white).frame(width: 3, height: 3)
                }
            }, title: "你的设备软件定位", desc: "估算范围圆心")
            row(symbol: {
                Circle().fill(Theme.gold).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color(hex: 0x050A0E), lineWidth: 1))
            }, title: "阈值内命中列车的估算位置", desc: nil)
            if showOutside {
                row(symbol: {
                    Circle().stroke(Color(hex: 0xD9E4F2), lineWidth: 1.8).frame(width: 10, height: 10)
                }, title: "阈值外最近车次", desc: "仅无命中时显示，空心样式")
            }
            row(symbol: {
                Line().stroke(Theme.gold.opacity(0.85), style: StrokeStyle(lineWidth: 1.8, dash: [4, 3])).frame(width: 18, height: 4)
            }, title: "估算区间 / 虚拟连线", desc: nil)
            row(symbol: {
                Circle().stroke(Theme.gold.opacity(0.85), style: StrokeStyle(lineWidth: 1.4, dash: [3, 2])).frame(width: 12, height: 12)
            }, title: "haversine 阈值圆", desc: "估算范围")
        }
    }

    private func row<Symbol: View>(@ViewBuilder symbol: () -> Symbol, title: String, desc: String?) -> some View {
        HStack(alignment: .top, spacing: 6) {
            symbol()
                .frame(width: 20, height: 14, alignment: .center)
            Text(title)
                .font(.appSystem(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            if let desc {
                Text("— \(desc)")
                    .font(.appSystem(size: 10))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return p
        }
    }
}
