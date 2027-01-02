import SwiftUI

struct FuelLaunchPresentation<Content: View>: View {
    var isOnboarding: Bool = false
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var started = false
    @State private var elapsed: Double = 0
    @State private var lastFrameDate: Date?
    @State private var revealed = false
    @State private var didSplashHaptic = false

    // Exact match to FuelMark's yellow background so the icon blends seamlessly
    private let splashYellow = Color.fuelYellow

    var body: some View {
        ZStack {
            content()
                .scaleEffect(revealed || reduceMotion ? 1.0 : 0.985)
                .animation(.easeOut(duration: 0.30), value: revealed)

            if !revealed {
                if reduceMotion {
                    Color("LaunchCharcoal")
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                } else {
                    TimelineView(.animation) { timeline in
                        splashView(elapsed: elapsed)
                            .onChange(of: timeline.date) { _, now in
                                advanceClock(to: now)
                            }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
        }
        .task {
            if reduceMotion {
                await Task.yield()
                withAnimation(.easeOut(duration: 0.22)) { revealed = true }
                return
            }

            // Let initial app boot settle so the 60fps splash plays with zero frame skips
            try? await Task.sleep(nanoseconds: 220_000_000)
            lastFrameDate = Date()
            started = true
        }
    }

    @MainActor
    private func advanceClock(to now: Date) {
        guard started, !revealed else { return }
        if let last = lastFrameDate {
            // Clamp dt so a cold-boot hitch never skips the splash wave
            let dt = min(1.0 / 30.0, max(0, now.timeIntervalSince(last)))
            elapsed += dt
        }
        lastFrameDate = now

        if elapsed >= 0.08 && !didSplashHaptic {
            didSplashHaptic = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        if elapsed >= 1.58 {
            revealed = true
        }
    }

    // MARK: - Easing Helpers

    private func clamp01(_ v: Double) -> Double { max(0, min(1, v)) }
    private func invLerp(_ a: Double, _ b: Double, _ v: Double) -> Double { clamp01((v - a) / (b - a)) }
    private func easeOutCubic(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func easeOutQuart(_ x: Double) -> Double { 1 - pow(1 - x, 4) }

    // MARK: - 60fps Restrained Liquid Yellow Splash + Real FuelMark

    @ViewBuilder
    private func splashView(elapsed t: Double) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cx = w / 2
            let cy = h / 2
            let maxR = hypot(w, h) * 0.68

            // Phase 1 (0.00 -> 0.62s): Clean, physical asymmetric yellow liquid splash across black
            let splashP = easeOutQuart(invLerp(0.0, 0.62, t))

            // Phase 2 (0.42 -> 0.78s): Real FuelMark settles directly on the yellow canvas (no bounce, no box)
            let iconP = easeOutCubic(invLerp(0.42, 0.78, t))

            // Phase 3 (1.18 -> 1.56s): Clean Apple-native dissolve into the app
            let exitP = easeOutCubic(invLerp(1.18, 1.56, t))
            let overallOpacity = 1.0 - exitP

            ZStack {
                // Pure black base until the yellow splash fills the screen
                Color("LaunchCharcoal")
                    .opacity(t < 0.64 ? 1.0 : 0.0)

                // Clean, bold asymmetric liquid splash wave (no cartoon droplets or ripple rings)
                Canvas { ctx, _ in
                    guard started && splashP > 0.001 else { return }
                    let baseR = CGFloat(splashP) * maxR
                    // Smooth organic fluid contour that flattens cleanly as it fills the frame
                    let turbulence = sin(splashP * .pi) * 0.16
                    let segments = 120
                    var path = Path()

                    for i in 0...segments {
                        let theta = (Double(i) / Double(segments)) * 2.0 * .pi
                        let wave =
                            0.58 * sin(theta * 3.0 + 0.6) +
                            0.28 * cos(theta * 5.0 - 0.9) +
                            0.14 * sin(theta * 7.0 + 1.8)
                        let r = baseR * CGFloat(1.0 + turbulence * wave)
                        let px = cx + CGFloat(cos(theta)) * r
                        let py = cy + CGFloat(sin(theta)) * r
                        if i == 0 {
                            path.move(to: CGPoint(x: px, y: py))
                        } else {
                            path.addLine(to: CGPoint(x: px, y: py))
                        }
                    }
                    path.closeSubpath()

                    var splashCtx = ctx
                    splashCtx.opacity = overallOpacity
                    splashCtx.fill(path, with: .color(splashYellow))
                }
                .frame(width: w, height: h)

                // Seamless real FuelMark directly on matching yellow (zero box, zero shadow, zero extra text)
                if iconP > 0.005 {
                    Image("FuelMark")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 118, height: 118)
                        .scaleEffect(0.93 + 0.07 * iconP + exitP * 0.06)
                        .opacity(iconP * overallOpacity)
                        .position(x: cx, y: cy)
                }
            }
            .frame(width: w, height: h)
        }
    }
}
