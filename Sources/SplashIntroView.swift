import SwiftUI

/// 「550W 站务推演」概念片头（纯原生 SwiftUI：Canvas + TimelineView，零 WebView、无视频 / GIF 资源）。
///
/// 冷启动时由 `RootView` 叠加在主界面之上，约 3.4 秒进度条走满后自动淡出进入主界面；
/// 点击右上角「跳过片头」立即平滑淡出。可在「设置 → 启动动画（550W 片头）」关闭。
struct SplashIntroView: View {
    /// 持久化开关键（`@AppStorage`），默认开启。
    static let storageKey = "stationscreen.showSplash"
    /// 片头总时长（秒）。
    static let duration: Double = 3.4
    /// 淡出时长（秒）。
    static let fadeDuration: Double = 0.45

    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var progress: CGFloat = 0
    @State private var contentOpacity: Double = 1
    @State private var entered = false
    @State private var started = false
    @State private var fadingOut = false
    @State private var startDate = Date()
    @State private var finishWork: DispatchWorkItem?

    // MARK: - 调色板（片头固定暖金 / 余烬红，不随系统浅色深色切换）

    private let baseBlack = Color(hex: 0x0B090A)
    private let ember = Color(hex: 0xFF5A2E)
    private let goldBright = Color(hex: 0xFFE2B0)
    private let goldLight = Color(hex: 0xF5C885)
    private let goldMid = Color(hex: 0xDDA45E)
    private let cream = Color(hex: 0xF7EFE2)
    private let warmGray = Color(hex: 0x9C8D7B)

    // MARK: - Body

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let usableHeight = max(1, proxy.size.height - insets.top - insets.bottom)
            let contentWidth = min(proxy.size.width, 540)
            let s = max(0.45, min(contentWidth / 393, usableHeight / 720, 1.35))
            let dial = 248 * s

            ZStack {
                background(s: s)
                    .ignoresSafeArea()

                // 画面中轴细线
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, goldMid.opacity(0.13), goldMid.opacity(0.05), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 1)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    topBar(s: s)
                        .padding(.horizontal, 18 * s)
                        .padding(.top, insets.top + 6)

                    Spacer(minLength: 0)
                        .frame(maxHeight: 58 * s)

                    radarView()
                        .frame(width: dial, height: dial)

                    Spacer(minLength: 0)
                        .frame(maxHeight: 46 * s)

                    titleBlock(s: s)
                        .padding(.horizontal, 16 * s)

                    Spacer(minLength: 8)

                    bottomBlock(s: s)
                        .padding(.horizontal, 20 * s)
                        .padding(.bottom, insets.bottom + 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .contentShape(Rectangle())
            .opacity(contentOpacity)
        }
        // 片头是深色画面：强制深色外观，让状态栏在片头期间显示浅色文字。
        .preferredColorScheme(.dark)
        .onAppear(perform: beginIfNeeded)
        .onDisappear {
            finishWork?.cancel()
        }
    }

    // MARK: - 背景

    private func background(s: CGFloat) -> some View {
        ZStack {
            baseBlack

            // 右上暖棕橙光晕
            RadialGradient(
                colors: [
                    Color(hex: 0x9A4419).opacity(0.62),
                    Color(hex: 0x5A250E).opacity(0.40),
                    Color(hex: 0x2A1108).opacity(0.18),
                    .clear
                ],
                center: UnitPoint(x: 0.94, y: 0.18),
                startRadius: 4,
                endRadius: 430 * s
            )

            // 左上极淡暖棕光
            RadialGradient(
                colors: [
                    Color(hex: 0x7A3616).opacity(0.42),
                    Color(hex: 0x331509).opacity(0.16),
                    .clear
                ],
                center: UnitPoint(x: 0.04, y: 0.12),
                startRadius: 0,
                endRadius: 300 * s
            )

            // 中央雷达背后的暖光
            RadialGradient(
                colors: [
                    Color(hex: 0xB8541C).opacity(0.30),
                    Color(hex: 0x6A2C10).opacity(0.18),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.33),
                startRadius: 0,
                endRadius: 330 * s
            )

            // 左侧中部的淡红棕余温
            RadialGradient(
                colors: [
                    Color(hex: 0x7A2E14).opacity(0.32),
                    Color(hex: 0x3A1508).opacity(0.12),
                    .clear
                ],
                center: UnitPoint(x: 0.06, y: 0.46),
                startRadius: 0,
                endRadius: 290 * s
            )

            // 底部压暗，保证进度条与免责小字清晰
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.55)],
                startPoint: UnitPoint(x: 0.5, y: 0.55),
                endPoint: .bottom
            )
        }
    }

    // MARK: - 顶栏

    private func topBar(s: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 10 * s) {
            // 金色菱形框小徽标
            ZStack {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(goldMid.opacity(0.68), lineWidth: 1)
                DiamondShape()
                    .stroke(goldLight, lineWidth: 1.4 * s)
                    .frame(width: 13 * s, height: 13 * s)
                Circle()
                    .fill(goldBright)
                    .frame(width: 3 * s, height: 3 * s)
            }
            .frame(width: 40 * s, height: 40 * s)

            VStack(alignment: .leading, spacing: 3 * s) {
                Text("RAIL // 550W")
                    .font(.appSystem(size: 14 * s, weight: .semibold, design: .monospaced))
                    .tracking(1.2 * s)
                    .foregroundStyle(cream)
                Text("中国铁路 · 站务推演")
                    .font(.appSystem(size: 10.5 * s, weight: .regular))
                    .tracking(1.6 * s)
                    .foregroundStyle(warmGray)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            Spacer(minLength: 8)

            // 「跳过片头 ↗」
            Button(action: fadeOutAndFinish) {
                HStack(spacing: 7 * s) {
                    Text("跳过片头")
                        .font(.appSystem(size: 14 * s, weight: .semibold))
                        .tracking(1.2 * s)
                        .foregroundStyle(cream)
                    ZStack {
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [goldLight.opacity(0.32), goldMid.opacity(0.16)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .stroke(goldLight.opacity(0.48), lineWidth: 0.8)
                        Image(systemName: "arrow.up.right")
                            .font(.appSystem(size: 10.5 * s, weight: .bold))
                            .foregroundStyle(goldBright)
                    }
                    .frame(width: 21 * s, height: 21 * s)
                }
                .padding(.leading, 14 * s)
                .padding(.trailing, 8 * s)
                .padding(.vertical, 8 * s)
                .background(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(goldMid.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(goldMid.opacity(0.55), lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(SplashTapStyle())
            .accessibilityLabel("跳过片头")
            .accessibilityIdentifier("splashSkipButton")
        }
    }

    // MARK: - 中央雷达刻度环

    private func radarView() -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : max(0, timeline.date.timeIntervalSince(startDate))
            Canvas { context, size in
                RadarPainter.paint(&context, size: size, t: t)
            }
        }
        .scaleEffect(entered || reduceMotion ? 1 : 0.92)
        .opacity(entered ? 1 : 0)
        .accessibilityHidden(true)
    }

    // MARK: - 标题区

    private func titleBlock(s: CGFloat) -> some View {
        VStack(spacing: 0) {
            // 小字：550W —— 站务推演中枢
            HStack(spacing: 8 * s) {
                Text("550W")
                    .font(.appSystem(size: 12.5 * s, weight: .semibold, design: .monospaced))
                    .tracking(1.6 * s)
                    .foregroundStyle(goldMid)
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [goldMid.opacity(0.05), goldMid.opacity(0.78), goldMid.opacity(0.05)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 40 * s, height: 1)
                Text("站务推演中枢")
                    .font(.appSystem(size: 12.5 * s, weight: .medium))
                    .tracking(2.6 * s)
                    .padding(.leading, 2.6 * s)
                    .foregroundStyle(goldLight.opacity(0.92))
            }
            .lineLimit(1)
            .padding(.bottom, 2 * s)
            .opacity(entered ? 1 : 0)

            // 超大号暖金金属渐变字 550W（W 略小并基线对齐）
            HStack(alignment: .lastTextBaseline, spacing: 2 * s) {
                Text("550")
                    .font(.appSystem(size: 96 * s, weight: .heavy))
                    .tracking(-2.5 * s)
                Text("W")
                    .font(.appSystem(size: 58 * s, weight: .heavy))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0xFFF1D6), location: 0.0),
                        .init(color: Color(hex: 0xFFDCA2), location: 0.28),
                        .init(color: Color(hex: 0xEDB56C), location: 0.58),
                        .init(color: Color(hex: 0xD08F49), location: 0.82),
                        .init(color: Color(hex: 0xB87838), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: Color(hex: 0xE8A858).opacity(0.35), radius: 20 * s, x: 0, y: 2 * s)

            // 粗体暖白大字：站务推演
            Text("站务推演")
                .font(.appSystem(size: 54 * s, weight: .heavy))
                .tracking(11 * s)
                .padding(.leading, 11 * s) // 补偿字距在末字后留下的空白，保持视觉居中
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: 0xFFFAF1), Color(hex: 0xF1E3CE)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 2 * s)

            // 副标：— 中国铁路 · 车站信息屏 —
            HStack(spacing: 10 * s) {
                subtitleLine(s: s, leading: true)
                Text("中国铁路 · 车站信息屏")
                    .font(.appSystem(size: 15 * s, weight: .medium))
                    .tracking(3.4 * s)
                    .padding(.leading, 3.4 * s)
                    .foregroundStyle(cream.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize()
                subtitleLine(s: s, leading: false)
            }
            .padding(.top, 12 * s)
        }
    }

    private func subtitleLine(s: CGFloat, leading: Bool) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: leading
                        ? [goldMid.opacity(0.05), goldMid.opacity(0.85)]
                        : [goldMid.opacity(0.85), goldMid.opacity(0.05)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 26 * s, height: 1)
    }

    // MARK: - 底部：进度条 + 免责小字

    private func bottomBlock(s: CGFloat) -> some View {
        VStack(spacing: 11 * s) {
            GeometryReader { barProxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [ember, Color(hex: 0xFF8A3C), goldBright],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, barProxy.size.width * min(max(progress, 0), 1)))
                        .shadow(color: goldLight.opacity(0.55), radius: 4, x: 0, y: 0)
                }
            }
            .frame(height: 3.5)

            Text("非官方原创概念片头 · 与影片出品方及铁路部门无关")
                .font(.appSystem(size: 10.5 * s, weight: .regular))
                .tracking(1.4 * s)
                .padding(.leading, 1.4 * s)
                .foregroundStyle(warmGray)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    // MARK: - 时序控制

    private func beginIfNeeded() {
        guard !started else { return }
        started = true
        startDate = Date()
        withAnimation(.easeOut(duration: 0.85)) {
            entered = true
        }
        withAnimation(.timingCurve(0.22, 0.05, 0.28, 1.0, duration: Self.duration)) {
            progress = 1
        }
        let work = DispatchWorkItem { fadeOutAndFinish() }
        finishWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration, execute: work)
    }

    private func fadeOutAndFinish() {
        guard !fadingOut else { return }
        fadingOut = true
        finishWork?.cancel()
        withAnimation(.easeOut(duration: Self.fadeDuration)) {
            contentOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fadeDuration) {
            onFinish()
        }
    }
}

// MARK: - 顶栏徽标菱形

private struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

// MARK: - 跳过按钮按压反馈

private struct SplashTapStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 雷达刻度环 Canvas 画笔

/// 多层同心虚线环、细刻度表盘、红橙点缀弧线与圆点（慢速反向旋转）、
/// 中心暖金发光圆盘与几何铁轨 / 道岔徽标。全部由 Canvas 矢量绘制。
private enum RadarPainter {
    private static let goldBright = Color(hex: 0xFFE2B0)
    private static let goldLight = Color(hex: 0xF5C885)
    private static let goldMid = Color(hex: 0xDDA45E)
    private static let ember = Color(hex: 0xFF5A2E)
    private static let emberDeep = Color(hex: 0xE0452A)
    private static let cream = Color(hex: 0xFFF6E8)

    static func paint(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let R = min(size.width, size.height) / 2
        let u = R / 124.0 // 以直径 248pt 为 1× 设计基准

        // 0. 环后暖光
        let haloR = R * 1.06
        ctx.fill(
            Path(ellipseIn: CGRect(x: c.x - haloR, y: c.y - haloR, width: haloR * 2, height: haloR * 2)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(hex: 0x8F4118).opacity(0.0), location: 0.0),
                    .init(color: Color(hex: 0x8F4118).opacity(0.20), location: 0.62),
                    .init(color: Color(hex: 0x6B2E12).opacity(0.16), location: 0.84),
                    .init(color: Color.clear, location: 1.0)
                ]),
                center: c,
                startRadius: 0,
                endRadius: haloR
            )
        )

        // 1. 外层细环
        stroke(&ctx, circle(c, R * 0.965), goldMid.opacity(0.22), 1.0 * u)
        stroke(&ctx, circle(c, R * 0.935), goldMid.opacity(0.34), 1.1 * u)

        // 2. 外圈刻度表盘（慢速旋转）
        let dialAngle = t * 4.0
        let tickCount = 120
        for i in 0..<tickCount {
            let deg = Double(i) * (360.0 / Double(tickCount)) + dialAngle
            let major = i % 5 == 0
            let major45 = i % 15 == 0
            let inner = R * (major ? 0.845 : 0.868)
            let outer = R * (major45 ? 0.918 : (major ? 0.905 : 0.892))
            var p = Path()
            p.move(to: polar(c, inner, deg))
            p.addLine(to: polar(c, outer, deg))
            let color: Color
            if i % 20 == 0 {
                color = ember.opacity(0.85)
            } else if major45 {
                color = goldLight.opacity(0.75)
            } else if major {
                color = goldLight.opacity(0.50)
            } else {
                color = goldMid.opacity(0.26)
            }
            stroke(&ctx, p, color, (major ? 1.2 : 0.8) * u, cap: .butt)
        }

        // 3. 虚线同心环
        stroke(&ctx, circle(c, R * 0.805), goldMid.opacity(0.30), 1.0 * u, dash: [1.6 * u, 6.0 * u])
        stroke(&ctx, circle(c, R * 0.755), goldMid.opacity(0.16), 1.0 * u)
        stroke(&ctx, circle(c, R * 0.690), goldMid.opacity(0.34), 1.0 * u, dash: [1.2 * u, 5.2 * u])
        stroke(&ctx, circle(c, R * 0.645), goldMid.opacity(0.20), 1.0 * u)
        stroke(&ctx, circle(c, R * 0.565), goldMid.opacity(0.32), 1.0 * u, dash: [1.4 * u, 7.5 * u])
        stroke(&ctx, circle(c, R * 0.515), goldMid.opacity(0.32), 1.3 * u)

        // 4. 红橙点缀弧线（多组反向慢速旋转）
        let a1 = t * 9.0 - 60.0
        glowArc(&ctx, c, R * 0.755, a1, a1 + 52, ember, 1.9 * u)
        glowArc(&ctx, c, R * 0.755, a1 + 60, a1 + 74, ember.opacity(0.65), 1.5 * u)

        let a2 = -t * 6.0 + 20.0
        glowArc(&ctx, c, R * 0.935, a2, a2 + 34, goldLight, 1.6 * u)
        glowArc(&ctx, c, R * 0.935, a2 + 190, a2 + 214, goldMid.opacity(0.80), 1.4 * u)

        let a3 = t * 11.0 + 110.0
        glowArc(&ctx, c, R * 0.515, a3, a3 + 68, ember, 2.0 * u)
        glowArc(&ctx, c, R * 0.515, a3 + 80, a3 + 96, ember.opacity(0.55), 1.5 * u)
        glowArc(&ctx, c, R * 0.515, a3 + 200, a3 + 240, emberDeep.opacity(0.50), 1.4 * u)

        // 5. 亮金 / 白金弧线（反向）
        let a4 = -t * 7.0 - 30.0
        glowArc(&ctx, c, R * 0.585, a4, a4 + 62, goldBright, 2.2 * u)
        let a5 = t * 5.0 + 160.0
        glowArc(&ctx, c, R * 0.585, a5, a5 + 26, goldLight.opacity(0.80), 1.6 * u)

        // 6. 内圈细刻度
        let innerTickCount = 60
        for i in 0..<innerTickCount {
            let deg = Double(i) * 6.0 - t * 5.0
            let long = i % 5 == 0
            var p = Path()
            p.move(to: polar(c, R * 0.548, deg))
            p.addLine(to: polar(c, R * (long ? 0.526 : 0.536), deg))
            stroke(&ctx, p, goldMid.opacity(long ? 0.55 : 0.30), (long ? 1.0 : 0.7) * u, cap: .butt)
        }

        // 7. 轨道上的红橙 / 暖金圆点（缓慢公转）
        orbitDot(&ctx, c: c, radius: R * 0.805, deg: t * 16.0 + 300.0, dotRadius: 2.6 * u, color: ember)
        orbitDot(&ctx, c: c, radius: R * 0.805, deg: t * 16.0 + 120.0, dotRadius: 2.2 * u, color: emberDeep.opacity(0.90))
        orbitDot(&ctx, c: c, radius: R * 0.690, deg: -t * 12.0 + 60.0, dotRadius: 1.9 * u, color: goldLight)
        orbitDot(&ctx, c: c, radius: R * 0.690, deg: -t * 12.0 + 240.0, dotRadius: 1.7 * u, color: goldMid.opacity(0.80))
        orbitDot(&ctx, c: c, radius: R * 0.935, deg: -t * 8.0 + 200.0, dotRadius: 2.4 * u, color: ember.opacity(0.90))

        // 8. 上 / 下三角指针
        pointer(&ctx, c: c, radius: R * 0.955, deg: 270, size: 5.0 * u, color: ember.opacity(0.90))
        pointer(&ctx, c: c, radius: R * 0.955, deg: 90, size: 4.2 * u, color: goldMid.opacity(0.85))
        pointer(&ctx, c: c, radius: R * 0.628, deg: 270, size: 4.2 * u, color: goldLight.opacity(0.85))
        pointer(&ctx, c: c, radius: R * 0.628, deg: 90, size: 4.2 * u, color: goldLight.opacity(0.85))

        // 9. 中心发光圆盘
        let discR = R * 0.44
        ctx.fill(
            Path(ellipseIn: CGRect(x: c.x - discR, y: c.y - discR, width: discR * 2, height: discR * 2)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(hex: 0x8A4416).opacity(0.82), location: 0.0),
                    .init(color: Color(hex: 0x4E2410).opacity(0.88), location: 0.55),
                    .init(color: Color(hex: 0x1D0D07).opacity(0.94), location: 1.0)
                ]),
                center: c,
                startRadius: 0,
                endRadius: discR
            )
        )

        // 10. 圆盘内的点阵纹理（4 圈同心小点，缓慢转动）
        let dotRings: [(CGFloat, Int)] = [(0.325, 38), (0.365, 44), (0.402, 50), (0.432, 56)]
        for (idx, ring) in dotRings.enumerated() {
            let rr = R * ring.0
            let count = ring.1
            let dr = 0.95 * u
            for i in 0..<count {
                let deg = Double(i) * 360.0 / Double(count) + Double(idx) * 2.4 + t * 2.0
                let p = polar(c, rr, deg)
                ctx.fill(
                    Path(ellipseIn: CGRect(x: p.x - dr, y: p.y - dr, width: dr * 2, height: dr * 2)),
                    with: .color(goldMid.opacity(0.34))
                )
            }
        }

        // 11. 圆盘边缘光环与高光弧
        stroke(&ctx, circle(c, discR), goldMid.opacity(0.55), 1.5 * u)
        stroke(&ctx, circle(c, discR + 5.0 * u), goldMid.opacity(0.18), 1.0 * u, dash: [1.2 * u, 4.2 * u])
        glowArc(&ctx, c, discR - 1.5 * u, 34, 146, goldBright, 2.6 * u)      // 下方亮弧
        glowArc(&ctx, c, discR - 1.5 * u, 198, 246, goldLight, 2.2 * u)      // 左上弧
        glowArc(&ctx, c, discR - 1.5 * u, 294, 320, goldLight.opacity(0.80), 1.8 * u)
        stroke(&ctx, circle(c, R * 0.315), goldMid.opacity(0.35), 1.1 * u)

        // 12. 几何铁轨 / 道岔徽标
        let topY = c.y - R * 0.150
        let bottomY = c.y + R * 0.178
        let topHalf = R * 0.030
        let bottomHalf = R * 0.098
        let railWidth = R * 0.034

        // 顶部圆灯点
        let dotCenter = CGPoint(x: c.x, y: c.y - R * 0.215)
        let dotR = R * 0.044
        let dotGlowR = dotR * 3.0
        ctx.fill(
            Path(ellipseIn: CGRect(x: dotCenter.x - dotGlowR, y: dotCenter.y - dotGlowR, width: dotGlowR * 2, height: dotGlowR * 2)),
            with: .radialGradient(
                Gradient(colors: [goldBright.opacity(0.55), goldBright.opacity(0.0)]),
                center: dotCenter,
                startRadius: 0,
                endRadius: dotGlowR
            )
        )
        ctx.fill(
            Path(ellipseIn: CGRect(x: dotCenter.x - dotR, y: dotCenter.y - dotR, width: dotR * 2, height: dotR * 2)),
            with: .color(goldBright)
        )
        stroke(&ctx, circle(dotCenter, dotR * 1.9), goldLight.opacity(0.45), 1.1 * u)

        let railShading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [cream, goldLight]),
            startPoint: CGPoint(x: c.x, y: topY),
            endPoint: CGPoint(x: c.x, y: bottomY)
        )

        // 梯形双轨（上窄下宽）
        for dir in [-1.0, 1.0] {
            var p = Path()
            p.move(to: CGPoint(x: c.x + CGFloat(dir) * topHalf, y: topY))
            p.addLine(to: CGPoint(x: c.x + CGFloat(dir) * bottomHalf, y: bottomY))
            ctx.stroke(p, with: railShading, style: StrokeStyle(lineWidth: railWidth, lineCap: .round))
        }

        // 横枕（3 根）
        let sleeperFractions: [CGFloat] = [0.36, 0.63, 0.90]
        for f in sleeperFractions {
            let y = topY + (bottomY - topY) * f
            let half = (topHalf + (bottomHalf - topHalf) * f) + R * 0.016
            var p = Path()
            p.move(to: CGPoint(x: c.x - half, y: y))
            p.addLine(to: CGPoint(x: c.x + half, y: y))
            ctx.stroke(p, with: railShading, style: StrokeStyle(lineWidth: railWidth * 0.86, lineCap: .round))
        }
    }

    // MARK: - 基础绘制辅助

    private static func circle(_ c: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func polar(_ c: CGPoint, _ radius: CGFloat, _ deg: Double) -> CGPoint {
        let rad = deg * .pi / 180
        return CGPoint(x: c.x + CGFloat(cos(rad)) * radius, y: c.y + CGFloat(sin(rad)) * radius)
    }

    private static func arc(_ c: CGPoint, _ radius: CGFloat, _ start: Double, _ end: Double) -> Path {
        var path = Path()
        let span = end - start
        let steps = max(8, Int(abs(span) / 2.5))
        for i in 0...steps {
            let deg = start + span * Double(i) / Double(steps)
            let p = polar(c, radius, deg)
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        return path
    }

    private static func stroke(
        _ ctx: inout GraphicsContext,
        _ path: Path,
        _ color: Color,
        _ width: CGFloat,
        dash: [CGFloat] = [],
        cap: CGLineCap = .round
    ) {
        ctx.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: .round, dash: dash)
        )
    }

    /// 带两层光晕的弧线（宽而淡 → 中 → 细而亮）。
    private static func glowArc(
        _ ctx: inout GraphicsContext,
        _ c: CGPoint,
        _ radius: CGFloat,
        _ start: Double,
        _ end: Double,
        _ color: Color,
        _ width: CGFloat
    ) {
        let path = arc(c, radius, start, end)
        ctx.stroke(path, with: .color(color.opacity(0.20)), style: StrokeStyle(lineWidth: width * 4.2, lineCap: .round))
        ctx.stroke(path, with: .color(color.opacity(0.40)), style: StrokeStyle(lineWidth: width * 2.0, lineCap: .round))
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private static func orbitDot(
        _ ctx: inout GraphicsContext,
        c: CGPoint,
        radius: CGFloat,
        deg: Double,
        dotRadius: CGFloat,
        color: Color
    ) {
        let p = polar(c, radius, deg)
        let glowR = dotRadius * 3.2
        ctx.fill(
            Path(ellipseIn: CGRect(x: p.x - glowR, y: p.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .radialGradient(
                Gradient(colors: [color.opacity(0.45), color.opacity(0.0)]),
                center: p,
                startRadius: 0,
                endRadius: glowR
            )
        )
        ctx.fill(
            Path(ellipseIn: CGRect(x: p.x - dotRadius, y: p.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2)),
            with: .color(color)
        )
    }

    /// 沿半径方向朝外的小三角指针。
    private static func pointer(
        _ ctx: inout GraphicsContext,
        c: CGPoint,
        radius: CGFloat,
        deg: Double,
        size: CGFloat,
        color: Color
    ) {
        let rad = deg * .pi / 180
        let dx = CGFloat(cos(rad))
        let dy = CGFloat(sin(rad))
        let base = polar(c, radius, deg)
        let apex = CGPoint(x: base.x + dx * size, y: base.y + dy * size)
        let halfBase = size * 0.72
        let left = CGPoint(x: base.x - dy * halfBase, y: base.y + dx * halfBase)
        let right = CGPoint(x: base.x + dy * halfBase, y: base.y - dx * halfBase)
        var p = Path()
        p.move(to: apex)
        p.addLine(to: left)
        p.addLine(to: right)
        p.closeSubpath()
        ctx.fill(p, with: .color(color))
    }
}
