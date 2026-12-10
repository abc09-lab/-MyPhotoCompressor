import SwiftUI

// MARK: - 1. 動態流光折射背景（專為 Liquid Glass 打造）
struct LiquidAmbientBackground: View {
    @Environment(\.colorScheme) private var scheme
    @State private var animate = false

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                // 左上流光球（科技藍 / 靛青）
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.blue.opacity(scheme == .dark ? 0.28 : 0.16), .clear],
                            center: .center, startRadius: 10, endRadius: w * 0.65
                        )
                    )
                    .frame(width: w * 1.1, height: w * 1.1)
                    .offset(x: animate ? -w * 0.15 : w * 0.05, y: animate ? -h * 0.08 : h * 0.04)

                // 右中流光球（薄荷青 / 湖水綠）
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.cyan.opacity(scheme == .dark ? 0.22 : 0.14), .clear],
                            center: .center, startRadius: 10, endRadius: w * 0.6
                        )
                    )
                    .frame(width: w * 0.95, height: w * 0.95)
                    .offset(x: animate ? w * 0.25 : w * 0.05, y: animate ? h * 0.22 : h * 0.35)

                // 底部暖光球（紫羅蘭 / 琥珀微光）
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.purple.opacity(scheme == .dark ? 0.22 : 0.11), .clear],
                            center: .center, startRadius: 10, endRadius: w * 0.6
                        )
                    )
                    .frame(width: w * 1.0, height: w * 1.0)
                    .offset(x: animate ? -w * 0.05 : w * 0.2, y: animate ? h * 0.62 : h * 0.5)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 8.5).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}

// MARK: - 2. 液態玻璃卡片與膠囊修飾器
struct LiquidGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.32 : 0.75),
                                Color.white.opacity(scheme == .dark ? 0.06 : 0.15),
                                Color.white.opacity(scheme == .dark ? 0.18 : 0.45)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.28 : 0.06), radius: 12, x: 0, y: 6)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.35 : 0.8),
                                Color.white.opacity(0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.25 : 0.05), radius: 8, x: 0, y: 4)
    }
}

// MARK: - 3. 水滴彈性按鈕樣式
struct LiquidSpringButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

// MARK: - 4. 液態滑動確認條（防誤刪）
struct LiquidSlideToConfirm: View {
    let title: String
    let icon: String
    let accentColor: Color
    let onConfirm: () -> Void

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
                    .shadow(color: accentColor.opacity(0.4), radius: 6, y: 2)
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
                                    confirmed = true
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    withAnimation(.spring()) { dragOffset = maxDrag }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                        onConfirm()
                                        dragOffset = 0
                                        confirmed = false
                                    }
                                } else {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                        dragOffset = 0
                                    }
                                }
                            }
                    )
            }
            .frame(height: height)
        }
        .frame(height: 52)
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
