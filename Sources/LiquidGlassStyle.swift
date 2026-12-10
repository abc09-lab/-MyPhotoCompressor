import SwiftUI

// MARK: 1. 通用液態玻璃卡片與互動按鈕修飾器（兼容 iOS 26+ 原生 .glassEffect）
extension View {
    @ViewBuilder
    func liquidGlassCard(cornerRadius: CGFloat = 18, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(Color.white.opacity(0.22), lineWidth: 0.8))
        }
    }

    @ViewBuilder
    func liquidGlassCapsule(interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
        }
    }
}

// MARK: 2. 水滴按壓彈性按鈕樣式（Spring 物理回彈）
struct LiquidSpringButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.32, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

// MARK: 3. 滑動確認玻璃條（Slide to Confirm，防誤觸神器）
struct LiquidSlideToConfirm: View {
    let title: String
    let icon: String
    var accentColor: Color = .pink
    let onConfirm: () -> Void

    @State private var dragX: CGFloat = 0
    @State private var confirmed = false

    var body: some View {
        GeometryReader { geo in
            let knobSize: CGFloat = 44
            let maxTrack = max(1, geo.size.width - knobSize - 8)
            let progress = min(1, max(0, dragX / maxTrack))

            ZStack(alignment: .leading) {
                Capsule().fill(accentColor.opacity(0.15 + 0.25 * progress))
                Text(confirmed ? "✓ 已確認執行" : title)
                    .font(.subheadline.bold()).foregroundColor(.white.opacity(1.0 - 0.5 * progress))
                    .frame(maxWidth: .infinity)

                Circle().fill(accentColor)
                    .frame(width: knobSize, height: knobSize)
                    .overlay(Image(systemName: confirmed ? "checkmark" : icon).font(.headline).foregroundColor(.white))
                    .shadow(color: accentColor.opacity(0.5), radius: 6)
                    .padding(4)
                    .offset(x: dragX)
                    .gesture(DragGesture().onChanged { v in
                        guard !confirmed else { return }
                        dragX = max(0, min(maxTrack, v.translation.width))
                    }.onEnded { _ in
                        if dragX >= maxTrack * 0.85 {
                            confirmed = true; dragX = maxTrack
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onConfirm()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                withAnimation(.spring()) { confirmed = false; dragX = 0 }
                            }
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { dragX = 0 }
                        }
                    })
            }
            .liquidGlassCapsule(interactive: true)
        }
        .frame(height: 52)
    }
}
