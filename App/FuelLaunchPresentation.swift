import SwiftUI

struct FuelLaunchPresentation<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var capsuleVisible = false
    @State private var step = 0
    @State private var litTicks = 0
    @State private var revealed = false

    private let rowHeight: CGFloat = 36

    var body: some View {
        ZStack {
            content()
                .scaleEffect(revealed || reduceMotion ? 1.0 : 0.985)
                .animation(.easeOut(duration: 0.32), value: revealed)

            if !revealed {
                ZStack {
                    Color("LaunchCharcoal")

                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(Color.fuelYellow)
                                .frame(width: 8, height: 8)

                            // Mechanical bowser counter window
                            VStack(alignment: .leading, spacing: 0) {
                                Text("0.00 L")
                                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.36))
                                    .frame(height: rowHeight, alignment: .leading)

                                Text("1.89 $/L")
                                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.68))
                                    .frame(height: rowHeight, alignment: .leading)

                                HStack(spacing: 0) {
                                    Text("Fuel")
                                        .foregroundStyle(.white)
                                    Text("Trax")
                                        .foregroundStyle(Color.fuelYellow)
                                }
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .tracking(-0.4)
                                .frame(height: rowHeight, alignment: .leading)
                            }
                            .offset(y: -CGFloat(step) * rowHeight)
                            .frame(height: rowHeight, alignment: .top)
                            .clipped()
                        }

                        // Minimal matte mechanical ticks
                        HStack(spacing: 6) {
                            ForEach(0..<6, id: \.self) { idx in
                                Capsule()
                                    .fill(idx < litTicks ? Color.fuelYellow : Color.white.opacity(0.14))
                                    .frame(width: 18, height: 3)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color(white: 0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
                    .scaleEffect(capsuleVisible ? 1.0 : 0.92)
                    .opacity(capsuleVisible ? 1.0 : 0.0)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .identity,
                            removal: .opacity.combined(with: .scale(scale: 1.05))
                        )
                )
            }
        }
        .task {
            if reduceMotion {
                await Task.yield()
                withAnimation(.easeOut(duration: 0.22)) { revealed = true }
                return
            }

            // Crisp mechanical entrance
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                capsuleVisible = true
            }

            // Step 1: 0.00 L -> 1.89 $/L
            try? await Task.sleep(nanoseconds: 280_000_000)
            withAnimation(.easeOut(duration: 0.28)) {
                step = 1
                litTicks = 3
            }

            // Step 2: 1.89 $/L -> FuelTrax lock
            try? await Task.sleep(nanoseconds: 340_000_000)
            withAnimation(.spring(response: 0.40, dampingFraction: 0.82)) {
                step = 2
                litTicks = 6
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()

            // Crisp hold so FuelTrax reads cleanly, then Apple-native dissolve into Today
            try? await Task.sleep(nanoseconds: 680_000_000)
            withAnimation(.easeOut(duration: 0.38)) {
                revealed = true
            }
        }
    }
}
