import SwiftUI

// MARK: - 0. 暗房級高級色彩 Token（還原藍紫極光氛圍 + HIG 單一品牌主色規範）
enum AppThemeTokens {
    /// 唯一品牌主色：Light #1D4ED8 (6.70:1) / Dark #60A5FA (7.15:1)
    static func brandAccent(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.376, green: 0.647, blue: 0.980)
            : Color(red: 0.114, green: 0.306, blue: 0.847)
    }

    /// 次要極光氛圍色（僅用於環境底光與 AI 亮點，不作控制項主色）
    static func auroraSecondary(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.655, green: 0.545, blue: 0.980)
            : Color(red: 0.486, green: 0.227, blue: 0.929)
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

// MARK: - 1. 藍紫雙極光呼吸背景（還原你最喜歡的通透深邃質感）
struct LiquidAmbientBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var animate = false

    var body: some View {
        ZStack {
            (scheme == .dark
                ? Color(red: 0.035, green: 0.045, blue: 0.075)
                : Color(.systemGroupedBackground))
                .ignoresSafeArea()

            if !reduceTransparency {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let primaryGlow = AppThemeTokens.brandAccent(for: scheme)
                    let secondaryGlow = AppThemeTokens.auroraSecondary(for: scheme)

                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [primaryGlow.opacity(scheme == .dark ? 0.24 : 0.10), .clear],
                                    center: .center, startRadius: 10, endRadius: w * 0.75
                                )
                            )
                            .frame(width: w * 1.25, height: w * 1.25)
                            .offset(x: animate ? -w * 0.18 : -w * 0.05, y: animate ? -h * 0.12 : -h * 0.04)

                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [secondaryGlow.opacity(scheme == .dark ? 0.20 : 0.08), .clear],
                                    center: .center, startRadius: 10, endRadius: w * 0.7
                                )
                            )
                            .frame(width: w * 1.15, height: w * 1.15)
                            .offset(x: animate ? w * 0.22 : w * 0.08, y: animate ? h * 0.28 : h * 0.18)
                    }
                }
                .ignoresSafeArea()
            }
        }
        .onAppear {
            guard !reduceMotion, !reduceTransparency else { return }
            withAnimation(.easeInOut(duration: 10.0).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}
// MARK: - 2. 內容層通透卡片與功能層懸浮玻璃修飾器（強化鏡面高光折射）
struct LiquidGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let borderStyle: AnyShapeStyle = contrast == .increased
            ? AnyShapeStyle(Color.primary.opacity(0.45))
            : AnyShapeStyle(
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color.white.opacity(0.28), Color.white.opacity(0.08), Color.white.opacity(0.03)]
                        : [Color.white.opacity(0.95), Color.black.opacity(0.06)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

        content
            .background {
                if reduceTransparency {
                    shape.fill(Color(.secondarySystemGroupedBackground))
                } else {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(
                            LinearGradient(
                                colors: scheme == .dark
                                    ? [Color.white.opacity(interactive ? 0.10 : 0.06), Color.white.opacity(0.01)]
                                    : [Color.white.opacity(0.75), Color.white.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .clipShape(shape)
                        )
                }
            }
            .overlay(shape.stroke(borderStyle, lineWidth: contrast == .increased ? 1.5 : 0.8))
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let borderStyle: AnyShapeStyle = contrast == .increased
            ? AnyShapeStyle(Color.primary.opacity(0.5))
            : AnyShapeStyle(
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color.white.opacity(0.36), Color.white.opacity(0.08)]
                        : [Color.white.opacity(0.95), Color.black.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

        content
            .background {
                if reduceTransparency {
                    Capsule().fill(Color(.secondarySystemGroupedBackground))
                } else {
                    Capsule()
                        .fill(.thinMaterial)
                        .overlay(
                            LinearGradient(
                                colors: scheme == .dark
                                    ? [Color.white.opacity(interactive ? 0.13 : 0.07), Color.white.opacity(0.02)]
                                    : [Color.white.opacity(0.85), Color.white.opacity(0.55)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .clipShape(Capsule())
                        )
                }
            }
            .overlay(Capsule().stroke(borderStyle, lineWidth: contrast == .increased ? 1.5 : 0.85))
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.07), radius: 10, x: 0, y: 4)
    }
}

// MARK: - 3. 水滴彈性按鈕樣式
struct LiquidSpringButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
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
                    .fill(accentColor.opacity(0.16 + 0.22 * progress))
                    .overlay(Capsule().stroke(accentColor.opacity(0.45), lineWidth: 1))

                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(accentColor)
                    .frame(maxWidth: .infinity)
                    .opacity(Double(1.0 - progress * 1.4))

                Circle()
                    .fill(accentColor)
                    .frame(width: knobSize, height: knobSize)
                    .overlay(Image(systemName: icon).foregroundStyle(.white).font(.headline))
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

// MARK: - 5. 懸浮功能層專用液態玻璃修飾器（僅用於底部執行列 / 懸浮導航層）
struct LiquidFloatingDockModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let borderStyle: AnyShapeStyle = contrast == .increased
            ? AnyShapeStyle(Color.primary.opacity(0.5))
            : AnyShapeStyle(
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color.white.opacity(0.42), Color.white.opacity(0.10), Color.white.opacity(0.04)]
                        : [Color.white.opacity(0.95), Color.black.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

        content
            .background {
                if reduceTransparency {
                    shape.fill(Color(.secondarySystemGroupedBackground))
                } else {
                    shape
                        .fill(.regularMaterial)
                        .overlay(
                            LinearGradient(
                                colors: scheme == .dark
                                    ? [Color.white.opacity(0.12), Color.white.opacity(0.02)]
                                    : [Color.white.opacity(0.70), Color.white.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .clipShape(shape)
                        )
                }
            }
            .overlay(shape.stroke(borderStyle, lineWidth: contrast == .increased ? 1.5 : 0.95))
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.42 : 0.12), radius: 20, x: 0, y: 10)
    }
}

// MARK: - 6. 晶瑩高光玻璃主按鈕（取代死板實心方塊，保留透光折射與柔和光暈）
struct LiquidGlassProminentButtonStyle: ButtonStyle {
    let accent: Color
    let isDisabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        configuration.label
            .background {
                if isDisabled {
                    shape.fill(Color.secondary.opacity(0.22))
                } else if reduceTransparency {
                    shape.fill(accent)
                } else {
                    shape
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.88), accent.opacity(0.68)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            LinearGradient(
                                colors: [Color.white.opacity(0.35), .clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                            .clipShape(shape)
                        )
                }
            }
            .overlay(
                shape.stroke(
                    isDisabled
                        ? Color.white.opacity(0.08)
                        : Color.white.opacity(0.45),
                    lineWidth: 0.9
                )
            )
            .shadow(color: isDisabled ? .clear : accent.opacity(0.35), radius: 10, x: 0, y: 4)
            .scaleEffect(configuration.isPressed && !isDisabled ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - 7. View 快捷擴展
extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 18, interactive: Bool = false) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, interactive: interactive))
    }

    func liquidGlassCapsule(interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsuleModifier(interactive: interactive))
    }

    func liquidFloatingDock(cornerRadius: CGFloat = 24) -> some View {
        modifier(LiquidFloatingDockModifier(cornerRadius: cornerRadius))
    }

    func liquidAmbientBackground() -> some View {
        background(LiquidAmbientBackground())
    }
}
