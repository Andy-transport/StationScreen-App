import SwiftUI

/// 暗金液态玻璃色调。
enum GlassTone: Equatable {
    /// 未选中 / 普通按钮：无色暗玻璃。
    case neutral
    /// 选中 / 强调：暖金染色玻璃。
    case selected
    /// 主要操作（立即刷新 / 重新加载）：更明显的暖金染色玻璃。
    case primary

    /// 暖金染色强度（0 = 不染色）。
    var tintOpacity: Double {
        switch self {
        case .neutral: return 0
        case .selected: return 0.30
        case .primary: return 0.46
        }
    }
}

/// iOS 26+ 系统原生 Liquid Glass；iOS 17–25 回退为玻璃材质 + 镜面暖金描边。
/// 说明：按 Subway-Lite 的经验（iOS 26.5 上 GlassEffectContainer 曾崩溃），
/// 这里只用单个 `glassEffect`，不套 `GlassEffectContainer`。
@available(iOS 26.0, *)
@ViewBuilder
private func nativeGlassView<C: View, S: InsettableShape>(
    _ content: C,
    shape: S,
    tone: GlassTone,
    interactive: Bool
) -> some View {
    switch tone {
    case .neutral:
        if interactive {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.glassEffect(.regular, in: shape)
        }
    case .selected, .primary:
        if interactive {
            content.glassEffect(
                .regular.tint(Theme.gold.opacity(tone.tintOpacity)).interactive(),
                in: shape
            )
        } else {
            content.glassEffect(
                .regular.tint(Theme.gold.opacity(tone.tintOpacity)),
                in: shape
            )
        }
    }
}

/// iOS 17–25 的暗金玻璃回退背景：ultraThinMaterial 打底 + 黑曜石暗化 +
/// 暖金染色（选中态）+ 顶部镜面高光 + 暖金/白色渐变描边 + 柔和阴影。
private struct GlassFallbackSurface<S: InsettableShape>: View {
    let shape: S
    let tone: GlassTone
    let pressed: Bool

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(Theme.background.opacity(0.40))
            if tone.tintOpacity > 0 {
                shape.fill(
                    LinearGradient(
                        colors: [
                            Theme.gold.opacity(tone.tintOpacity + 0.08),
                            Theme.gold.opacity(tone.tintOpacity * 0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            // 顶部镜面高光
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(0.18), location: 0.0),
                        .init(color: Color.white.opacity(0.0), location: 0.44)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            if pressed {
                shape.fill(Color.white.opacity(0.10))
            }
            // 镜面边：左上白色高光 → 右下暖金描边
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(0.55), location: 0.0),
                        .init(color: Color.white.opacity(0.10), location: 0.30),
                        .init(color: Theme.gold.opacity(0.16), location: 0.66),
                        .init(color: Theme.gold.opacity(tone == .neutral ? 0.36 : 0.72), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.1
            )
        }
        .environment(\.colorScheme, .dark)
        .compositingGroup()
        .shadow(color: Color.black.opacity(0.38), radius: 5, x: 0, y: 2)
    }
}

private struct LiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tone: GlassTone
    let interactive: Bool

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 26.0, *) {
                nativeGlassView(content, shape: shape, tone: tone, interactive: interactive)
            } else {
                content.background(GlassFallbackSurface(shape: shape, tone: tone, pressed: false))
            }
        }
    }
}

/// 按钮样式内部的实际内容：iOS 26+ 原生交互玻璃；
/// iOS 17–25 回退玻璃 + 按压缩放/提亮高光。
private struct LiquidGlassButtonBody<S: InsettableShape>: View {
    let configuration: ButtonStyleConfiguration
    let shape: S
    let tone: GlassTone
    let interactive: Bool

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                nativeGlassView(configuration.label, shape: shape, tone: tone, interactive: interactive)
            } else {
                configuration.label
                    .background(
                        GlassFallbackSurface(shape: shape, tone: tone, pressed: configuration.isPressed)
                    )
                    .scaleEffect(configuration.isPressed ? 0.96 : 1)
                    .brightness(configuration.isPressed ? 0.06 : 0)
                    .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            }
        }
    }
}

/// 暗金液态玻璃按钮样式：把玻璃背景画在按钮标签上，按形状（胶囊 / 圆 / 圆角矩形）自适应。
struct LiquidGlassButtonStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    let tone: GlassTone
    let interactive: Bool

    init(shape: S, tone: GlassTone = .neutral, interactive: Bool = true) {
        self.shape = shape
        self.tone = tone
        self.interactive = interactive
    }

    func makeBody(configuration: Configuration) -> some View {
        LiquidGlassButtonBody(
            configuration: configuration,
            shape: shape,
            tone: tone,
            interactive: interactive
        )
    }
}

extension View {
    /// 胶囊形液态玻璃背景（静态 / 非按钮控件，如状态胶囊、搜索框）。
    func liquidGlass(tone: GlassTone = .neutral, interactive: Bool = false) -> some View {
        modifier(LiquidGlassModifier(shape: Capsule(), tone: tone, interactive: interactive))
    }

    /// 自定义形状的液态玻璃背景。
    func liquidGlass<S: InsettableShape>(in shape: S, tone: GlassTone = .neutral, interactive: Bool = false) -> some View {
        modifier(LiquidGlassModifier(shape: shape, tone: tone, interactive: interactive))
    }
}
