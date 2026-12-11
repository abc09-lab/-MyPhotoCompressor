import SwiftUI

// MARK: - 0. 暗房級克制色彩 Token（Apple HIG 單一品牌主色規範）
enum AppThemeTokens {
    /// 唯一品牌主色：Light #1D4ED8 (對比 6.70:1) / Dark #60A5FA (對比 7.15:1)
    static func brandAccent(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.376, green: 0.647, blue: 0.980)
            : Color(red: 0.114, green: 0.306, blue: 0.847)
    }

    /// 節省空間／EXIF 鎖定成功色：Light #15803D / Dark #4ADE80
    static func signalSuccess(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.290, green: 0.871, blue: 0.502)
            : Color(red: 0.082, green: 0.502, blue: 0.239)
    }

    /// 危險刪除警示色：Light #B91C1C / Dark #F87171
    static func signalDestructive(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.973, green: 0.443, blue: 0.443)
            : Color(red: 0.725, green: 0.110, blue: 0.110)
    }
}

// MARK: - 1. 克制單主色背景（減少視覺雜訊，將舞台留給相片內容）
struct LiquidAmbientBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var animate = false

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()

            if !reduceTransparency {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let accent = AppThemeTokens.brandAccent(for: scheme)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [accent.opacity(scheme == .dark ? 0.16 : 0.08), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: w * 0.65
                            )
                        )
                        .frame(width: w * 1.1, height: w * 1.1)
                        .offset(
                            x: animate ? -w * 0.12 : w * 0.04,
                            y: animate ? -h * 0.06 : h * 0.03
                        )
                }
                .ignoresSafeArea()
            }
        }
        .onAppear {
            guard !reduceMotion, !reduceTransparency else { return }
            withAnimation(.easeInOut(duration: 9.0).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}
// MARK: - 2. 內容層卡片與功能層懸浮膠囊修飾器（Apple HIG 兩層架構分離）
struct LiquidGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                reduceTransparency
                    ? AnyShapeStyle(Color(.secondarySystemGroupedBackground))
                    : AnyShapeStyle(.regularMaterial),
                in: shape
            )
            .overlay(
                shape.stroke(
                    contrast == .increased
                        ? Color.primary.opacity(0.45)
                        : (scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)),
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.22 : 0.04), radius: 8, x: 0, y: 4)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(
                reduceTransparency
                    ? AnyShapeStyle(Color(.secondarySystemGroupedBackground))
                    : AnyShapeStyle(.thinMaterial),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(
                    contrast == .increased
                        ? Color.primary.opacity(0.5)
                        : (scheme == .dark ? Color.white.opacity(0.24) : Color.black.opacity(0.10)),
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.25 : 0.06), radius: 8, x: 0, y: 4)
    }
}

// MARK: - 3. 水滴彈性按鈕樣式
struct LiquidSpringButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.68),
                value: configuration.isPressed
            )
    }
}
// MARK: - 4. 液態滑動確認條（防誤刪 + VoiceOver 輔具支援）
struct LiquidSlideToConfirm: View {
    let title: String
    let icon: String
    let accentColor: Color
    let onConfirm: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0
    @State private var confirmed = false

    var body: some View {
        GeometryReader { geo in
            let height: CGFloat = 52
            let knobSize: CGFloat = 44
            let maxDrag = max(1, geo.size.width - knobSize - 8)
            let progress = min(1, max(0, dragOffset / maxDrag))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(accentColor.opacity(0.15 + 0.2 * progress))
                    .overlay(Capsule().stroke(accentColor.opacity(0.45), lineWidth: 1))

                Text(title)
                    .font(.subheadline.bold())
                    .foregroundColor(accentColor)
                    .frame(maxWidth: .infinity)
                    .opacity(Double(1.0 - progress * 1.4))

                Circle()
                    .fill(accentColor)
                    .frame(width: knobSize, height: knobSize)
                    .overlay(Image(systemName: icon).foregroundColor(.white).font(.headline))
                    .shadow(color: accentColor.opacity(0.35), radius: 6, y: 2)
                    .padding(.leading, 4)
                    .offset(x: dragOffset)
                    .gesture(
                        DragGesture()
                            .onChanged { val in
                                guard !confirmed else { return }
                                dragOffset = min(max(0, val.translation.width), maxDrag)
                            }
                            .onEnded { _ in
                                guard !confirmed else { return }
                                if dragOffset > maxDrag * 0.82 {
                                    triggerConfirm(maxDrag: maxDrag)
                                } else {
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) {
                                        dragOffset = 0
                                    }
                                }
                            }
                    )
            }
            .frame(height: height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityHint("向右滑動或向上調整以確認執行")
            .accessibilityAdjustableAction { direction in
                if direction == .increment && !confirmed {
                    triggerConfirm(maxDrag: maxDrag)
                }
            }
        }
        .frame(height: 52)
    }

    private func triggerConfirm(maxDrag: CGFloat) {
        confirmed = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(reduceMotion ? nil : .spring()) { dragOffset = maxDrag }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            onConfirm()
            dragOffset = 0
            confirmed = false
        }
    }
}

// MARK: - 5. View 快捷擴展
extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 18, interactive: Bool = false) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, interactive: interactive))
    }

    func liquidGlassCapsule(interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsuleModifier(interactive: interactive))
    }

    func liquidAmbientBackground() -> some View {
        background(LiquidAmbientBackground())
    }
}
