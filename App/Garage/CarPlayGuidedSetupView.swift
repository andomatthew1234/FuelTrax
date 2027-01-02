import SwiftUI
import AVKit
import AVFoundation
import CoreMedia
import CoreVideo

// MARK: - Guided CarPlay & Shortcuts Step Data (iOS 27 Liquid Glass)

struct ShortcutsGuideStep: Identifiable, Equatable {
    let id: Int
    let badge: String
    let title: String
    let instruction: String
    let tapTarget: String
    let tip: String

    static let all: [ShortcutsGuideStep] = [
        ShortcutsGuideStep(
            id: 0,
            badge: "STEP 1 OF 4",
            title: "Open \"Automation\"",
            instruction: "Press Back (<) at the top-left, then tap Automation ›.",
            tapTarget: "< Back → Automation ›",
            tip: "On iOS 27, Automation lives in the Library menu behind the Back button."
        ),
        ShortcutsGuideStep(
            id: 1,
            badge: "STEP 2 OF 4",
            title: "Press the + at the bottom",
            instruction: "Inside Automation, press the floating + button at the bottom of the screen.",
            tapTarget: "Bottom +",
            tip: "This creates a new CarPlay automation."
        ),
        ShortcutsGuideStep(
            id: 2,
            badge: "STEP 3 OF 4",
            title: "Automation → CarPlay → Connected",
            instruction: "Select \"Automation\" below the search bar, pick CarPlay, then choose When CarPlay is Connected.",
            tapTarget: "Automation → CarPlay → Connected",
            tip: "Pick Run Immediately so it works hands-free when you plug in."
        ),
        ShortcutsGuideStep(
            id: 3,
            badge: "STEP 4 OF 4",
            title: "Search \"FuelTrax\" → Show Start Recommendation",
            instruction: "Search \"FuelTrax\" in the actions bar, then tap \"Show Start Recommendation\" and save.",
            tapTarget: "FuelTrax → Show Start Recommendation",
            tip: "You're all set! Repeat with Disconnects → End Start Recommendation if you want the card cleared on unplug."
        )
    ]
}

// MARK: - Native Picture-in-Picture (PiP) Floating Guide Controller

@MainActor
final class ShortcutsGuidePiPController: NSObject, ObservableObject {
    @Published var isPiPActive = false
    @Published var isPiPPossible = false
    @Published var isPaused = true
    @Published var currentStepIndex = 0
    @Published var pipSupported = AVPictureInPictureController.isPictureInPictureSupported()
    @Published var statusNote: String?

    let displayLayer = AVSampleBufferDisplayLayer()
    private var pipController: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?
    private var refreshTimer: Timer?
    private var autoAdvanceTimer: Timer?
    private var pendingAfterPiPStart: (() -> Void)?
    private var pendingStartWhenPossible = false

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor(red: 0.04, green: 0.045, blue: 0.042, alpha: 1).cgColor
        setupTimebase()
    }

    private func setupTimebase() {
        var timebase: CMTimebase?
        if CMTimebaseCreateWithSourceClock(
            allocator: kCFAllocatorDefault,
            sourceClock: CMClockGetHostTimeClock(),
            timebaseOut: &timebase
        ) == noErr, let tb = timebase {
            CMTimebaseSetTime(tb, time: CMClockGetTime(CMClockGetHostTimeClock()))
            CMTimebaseSetRate(tb, rate: 1.0)
            displayLayer.controlTimebase = tb
        }
    }

    func prepare() {
        configureAudioSession()
        attachIfNeeded()
        enqueueCurrentStepFrame()
        startFrameKeepAlive()
    }

    func attachIfNeeded() {
        guard pipController == nil, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self
        )
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.pipController = controller

        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] ctrl, _ in
            let possible = ctrl.isPictureInPicturePossible
            Task { @MainActor in
                guard let self else { return }
                self.isPiPPossible = possible
                if possible && self.pendingStartWhenPossible {
                    self.pendingStartWhenPossible = false
                    self.pipController?.startPictureInPicture()
                }
            }
        }
    }

    func startPiP(at stepIndex: Int, thenOpenURL openAction: (() -> Void)? = nil) {
        currentStepIndex = max(0, min(ShortcutsGuideStep.all.count - 1, stepIndex))
        statusNote = nil
        prepare()

        guard let pipController else {
            statusNote = "Picture-in-Picture is not supported on this device."
            openAction?()
            return
        }

        if pipController.isPictureInPictureActive {
            openAction?()
            return
        }

        pendingAfterPiPStart = openAction

        if pipController.isPictureInPicturePossible {
            pipController.startPictureInPicture()
        } else {
            pendingStartWhenPossible = true
            enqueueCurrentStepFrame()
            // Retry shortly after layer lays out and decodes initial frame
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { return }
                self.enqueueCurrentStepFrame()
                if self.pipController?.isPictureInPicturePossible == true {
                    self.pendingStartWhenPossible = false
                    self.pipController?.startPictureInPicture()
                } else if let fallback = self.pendingAfterPiPStart {
                    self.pendingAfterPiPStart = nil
                    self.pendingStartWhenPossible = false
                    fallback()
                }
            }
        }

        // Safety fallback so Shortcuts still opens even if PiP takes longer than expected
        if openAction != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
                guard let self, let pending = self.pendingAfterPiPStart else { return }
                self.pendingAfterPiPStart = nil
                pending()
            }
        }
    }

    func stopPiP() {
        pendingAfterPiPStart = nil
        pendingStartWhenPossible = false
        pipController?.stopPictureInPicture()
    }

    func teardown() {
        stopTimers()
        possibleObservation?.invalidate()
        possibleObservation = nil
    }

    func setStep(_ index: Int) {
        let clamped = max(0, min(ShortcutsGuideStep.all.count - 1, index))
        currentStepIndex = clamped
        enqueueCurrentStepFrame()
        pipController?.invalidatePlaybackState()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func startFrameKeepAlive() {
        guard refreshTimer == nil else { return }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.enqueueCurrentStepFrame()
            }
        }
    }

    private func stopTimers() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        autoAdvanceTimer?.invalidate()
        autoAdvanceTimer = nil
    }

    func enqueueCurrentStepFrame() {
        let step = ShortcutsGuideStep.all[currentStepIndex]
        let pts = displayLayer.controlTimebase.map { CMTimebaseGetTime($0) } ?? CMClockGetTime(CMClockGetHostTimeClock())
        guard let buffer = Self.renderSampleBuffer(for: step, presentationTime: pts) else { return }
        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        displayLayer.enqueue(buffer)
    }

    // MARK: High-Contrast 16:9 PiP Guide Card Renderer

    private static func renderSampleBuffer(for step: ShortcutsGuideStep, presentationTime: CMTime) -> CMSampleBuffer? {
        let width = 640
        let height = 360
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        var pixelBufferOut: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pixelBufferOut) == kCVReturnSuccess,
              let pixelBuffer = pixelBufferOut else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let ctx = CGContext(
            data: base,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)

        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }

        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let fuelYellow = UIColor(red: 1.0, green: 0.82, blue: 0.22, alpha: 1.0)
        let fuelInk = UIColor(red: 0.067, green: 0.075, blue: 0.067, alpha: 1.0)
        let accentGreen = UIColor(red: 0.24, green: 0.84, blue: 0.44, alpha: 1.0)

        fuelInk.setFill()
        ctx.fill(bounds)

        // Left signature FuelTrax Yellow spine
        fuelYellow.setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: 16, height: height))

        // Top Step Pill
        let pillRect = CGRect(x: 38, y: 26, width: 168, height: 34)
        fuelYellow.setFill()
        UIBezierPath(roundedRect: pillRect, cornerRadius: 17).fill()

        let badgeAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 16, weight: .heavy),
            .foregroundColor: fuelInk
        ]
        let badgeSize = step.badge.size(withAttributes: badgeAttrs)
        step.badge.draw(
            at: CGPoint(x: pillRect.midX - badgeSize.width / 2, y: pillRect.midY - badgeSize.height / 2),
            withAttributes: badgeAttrs
        )

        // Progress dots top-right
        for i in 0..<ShortcutsGuideStep.all.count {
            let dotRect = CGRect(x: 492 + i * 28, y: 37, width: i == step.id ? 20 : 10, height: 10)
            (i == step.id ? fuelYellow : UIColor.white.withAlphaComponent(0.24)).setFill()
            UIBezierPath(roundedRect: dotRect, cornerRadius: 5).fill()
        }

        // Title
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 28, weight: .bold),
            .foregroundColor: UIColor.white
        ]
        step.title.draw(in: CGRect(x: 38, y: 74, width: 570, height: 48), withAttributes: titleAttrs)

        // Highlighted Tap Target Box
        let isFinalStep = step.id == ShortcutsGuideStep.all.count - 1
        let targetRect = CGRect(x: 38, y: 132, width: 564, height: 54)
        UIColor.white.withAlphaComponent(0.08).setFill()
        UIBezierPath(roundedRect: targetRect, cornerRadius: 14).fill()
        (isFinalStep ? accentGreen : fuelYellow).withAlphaComponent(0.75).setStroke()
        let targetStroke = UIBezierPath(roundedRect: targetRect, cornerRadius: 14)
        targetStroke.lineWidth = 2
        targetStroke.stroke()

        let tapAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 20, weight: .bold),
            .foregroundColor: isFinalStep ? accentGreen : fuelYellow
        ]
        ("TAP:  " + step.tapTarget).draw(in: CGRect(x: 56, y: 146, width: 530, height: 30), withAttributes: tapAttrs)

        // Clear instruction body
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: UIColor.white.withAlphaComponent(0.85)
        ]
        step.instruction.draw(in: CGRect(x: 38, y: 202, width: 564, height: 96), withAttributes: bodyAttrs)

        // Bottom PiP Controls Hint
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: UIColor.white.withAlphaComponent(0.48)
        ]
        "Tap ⏮ / ⏭ on this PiP window to switch steps".draw(
            in: CGRect(x: 38, y: 318, width: 564, height: 24),
            withAttributes: hintAttrs
        )

        var formatDesc: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixelBuffer, formatDescriptionOut: &formatDesc) == noErr,
              let format = formatDesc else { return nil }

        var timing = CMSampleTimingInfo(duration: CMTime(seconds: 0.5, preferredTimescale: 600), presentationTimeStamp: presentationTime, decodeTimeStamp: .invalid)
        var sampleBufferOut: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: format,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBufferOut
        ) == noErr else { return nil }

        // Display immediately so iOS recognizes an active frame right away
        if let sb = sampleBufferOut,
           let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }

        return sampleBufferOut
    }
}

extension ShortcutsGuidePiPController: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPiPActive = true
            self.statusNote = nil
            if let openAction = self.pendingAfterPiPStart {
                self.pendingAfterPiPStart = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) {
                    openAction()
                }
            }
        }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in
            self.isPiPActive = false
            self.statusNote = error.localizedDescription
            if let openAction = self.pendingAfterPiPStart {
                self.pendingAfterPiPStart = nil
                openAction()
            }
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPiPActive = false
            self.autoAdvanceTimer?.invalidate()
            self.autoAdvanceTimer = nil
        }
    }
}

extension ShortcutsGuidePiPController: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        Task { @MainActor in
            self.isPaused = !playing
            self.autoAdvanceTimer?.invalidate()
            if playing {
                self.autoAdvanceTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        let next = (self.currentStepIndex + 1) % ShortcutsGuideStep.all.count
                        self.setStep(next)
                    }
                }
            }
            pictureInPictureController.invalidatePlaybackState()
        }
    }

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: CMTime(seconds: 600, preferredTimescale: 600))
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        MainActor.assumeIsolated { isPaused }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {
        Task { @MainActor in self.enqueueCurrentStepFrame() }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        let delta = skipInterval.seconds >= 0 ? 1 : -1
        Task { @MainActor in
            let next = max(0, min(ShortcutsGuideStep.all.count - 1, self.currentStepIndex + delta))
            self.setStep(next)
            completionHandler()
        }
    }
}

private struct PiPHostLayerView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> UIView {
        let view = HostView()
        view.backgroundColor = .clear
        view.displayLayer = layer
        view.layer.addSublayer(layer)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        layer.frame = uiView.bounds
    }

    private final class HostView: UIView {
        var displayLayer: AVSampleBufferDisplayLayer?
        override func layoutSubviews() {
            super.layoutSubviews()
            displayLayer?.frame = bounds
        }
    }
}

// MARK: - Guided Walkthrough Screen with iOS 27 Liquid Glass Shortcuts Previews + PiP

struct CarPlayGuidedSetupView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var pip = ShortcutsGuidePiPController()
    @State private var currentStep = 0

    private let steps = ShortcutsGuideStep.all

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    private var accentGreen: Color {
        colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Step Progress Strip
                HStack(spacing: 6) {
                    ForEach(steps) { step in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.snappy(duration: 0.26)) {
                                currentStep = step.id
                            }
                            pip.setStep(step.id)
                        } label: {
                            Capsule()
                                .fill(step.id == currentStep ? Color.fuelYellow : (step.id < currentStep ? accentGreen : Color.primary.opacity(0.14)))
                                .frame(height: 5)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)

                // Interactive Paged Guided Walkthrough Cards with Real Visible PiP Host Behind Card
                ZStack {
                    // Visible 16:9 AVSampleBufferDisplayLayer at opacity 1.0 behind the opaque card so iOS always enables PiP!
                    PiPHostLayerView(layer: pip.displayLayer)
                        .frame(width: 280, height: 158)
                        .allowsHitTesting(false)

                    TabView(selection: $currentStep) {
                        ForEach(steps) { step in
                            guidedStepCard(step)
                                .tag(step.id)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: 462)
                }
                .onChange(of: currentStep) { _, newValue in
                    pip.setStep(newValue)
                }

                // Previous / Next Step Controls
                HStack(spacing: 10) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.25)) {
                            currentStep = max(0, currentStep - 1)
                        }
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(currentStep == 0)
                    .opacity(currentStep == 0 ? 0.4 : 1)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.25)) {
                            currentStep = min(steps.count - 1, currentStep + 1)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(currentStep == steps.count - 1 ? "Done" : "Next Step")
                            if currentStep < steps.count - 1 {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                            }
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(currentStep == steps.count - 1)
                    .opacity(currentStep == steps.count - 1 ? 0.45 : 1)
                }

                // Primary CTA: Open Shortcuts App WITH Floating PiP Guide
                VStack(spacing: 10) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        pip.startPiP(at: currentStep) {
                            if let url = URL(string: "shortcuts://") {
                                openURL(url)
                            }
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Label("Open Shortcuts App", systemImage: "pip.enter")
                                .font(.headline.weight(.bold))
                            Text(pip.isPiPPossible ? "Opens with a floating PiP guide over Shortcuts" : "Starts floating guide & opens Apple Shortcuts")
                                .font(.caption2.weight(.semibold))
                                .opacity(0.75)
                        }
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if pip.pipSupported {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if pip.isPiPActive {
                                pip.stopPiP()
                            } else {
                                pip.startPiP(at: currentStep)
                            }
                        } label: {
                            Label(
                                pip.isPiPActive ? "Close Floating PiP Guide" : "Pop Out Floating PiP Guide Now",
                                systemImage: pip.isPiPActive ? "pip.exit" : "rectangle.inset.bottomright.filled"
                            )
                            .font(.caption.weight(.bold))
                            .foregroundStyle(pip.isPiPActive ? Color.fuelYellow : .secondary)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }

                    if let note = pip.statusNote {
                        Text(note)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("CarPlay and Shortcuts guided tour")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            pip.prepare()
        }
        .onDisappear {
            if !pip.isPiPActive {
                pip.teardown()
            }
        }
    }

    // MARK: Guided Step Card + Authentic iOS 27 Liquid Glass Shortcuts Screenshot Mockup

    private func guidedStepCard(_ step: ShortcutsGuideStep) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(step.badge)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.fuelYellow, in: Capsule())
                Spacer()
                Text("iOS 27 · Swipe ›")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ios27ShortcutsScreenshot(for: step.id)
                .frame(height: 234)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                Text(step.title)
                    .font(.headline.weight(.bold))
                Text(step.instruction)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.fuelYellow)
                Text(step.tip)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
        .padding(.horizontal, 2)
    }

    // MARK: Authentic iOS 27 Liquid Glass Shortcuts UI Previews (Steps 1–4)

    @ViewBuilder
    private func ios27ShortcutsScreenshot(for stepID: Int) -> some View {
        ZStack {
            Color.black

            switch stepID {
            case 0:
                // Step 1: Press Back (<), then Automation >
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ZStack {
                            Circle()
                                .fill(Color.fuelYellow.opacity(0.22))
                                .frame(width: 34, height: 34)
                                .overlay(Circle().strokeBorder(Color.fuelYellow, lineWidth: 2))
                            Image(systemName: "chevron.left")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.fuelYellow)
                        }
                        Text("1. Press Back")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelYellow)
                        Spacer()
                        Text("Select")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }

                    Text("Library")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)

                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.5))
                            Text("All Shortcuts")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white.opacity(0.55))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.3))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)

                        Divider().overlay(Color.white.opacity(0.08))

                        HStack(spacing: 10) {
                            Image(systemName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.fuelYellow)
                            Text("2. Automation")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.fuelYellow)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(Color.fuelYellow.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.fuelYellow, lineWidth: 1.5)
                        )
                    }
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Spacer()
                }
                .padding(14)

            case 1:
                // Step 2: Press the + at the bottom
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Circle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 30, height: 30)
                            .overlay(Image(systemName: "chevron.left").font(.caption2.weight(.bold)).foregroundStyle(.white))
                        Spacer()
                        Text("Automation")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Color.clear.frame(width: 30, height: 1)
                    }

                    // iOS 27 Glass Search Pill
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.caption2).foregroundStyle(.white.opacity(0.5))
                        Text("Search").font(.caption2).foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Image(systemName: "mic.fill").font(.caption2).foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.10), in: Capsule())

                    Spacer()

                    // Floating Bottom-Center Liquid Glass (+) Highlighted
                    VStack(spacing: 6) {
                        Text("Press + at the bottom")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelYellow)
                        Circle()
                            .fill(Color.fuelYellow.opacity(0.22))
                            .frame(width: 42, height: 42)
                            .overlay(Circle().strokeBorder(Color.fuelYellow, lineWidth: 2.2))
                            .overlay(Image(systemName: "plus").font(.subheadline.weight(.bold)).foregroundStyle(Color.fuelYellow))
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(14)

            case 2:
                // Step 3: Select "Automation" below the search bar -> CarPlay -> When CarPlay is Connected
                VStack(alignment: .leading, spacing: 9) {
                    // Search bar
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.caption2).foregroundStyle(.white.opacity(0.5))
                        Text("Search").font(.caption2).foregroundStyle(.white.opacity(0.45))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.10), in: Capsule())

                    // "Automation" pill below the search bar
                    HStack(spacing: 8) {
                        Text("1. Automation")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.fuelYellow, in: Capsule())

                        Image(systemName: "arrow.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.5))

                        HStack(spacing: 5) {
                            Image(systemName: "car.fill").font(.caption2)
                            Text("2. CarPlay").font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.indigo, in: Capsule())
                        Spacer()
                    }

                    // When CarPlay is Connected
                    VStack(spacing: 0) {
                        mockupCheckRow("3. When CarPlay is Connected", checked: true, highlighted: true)
                        Divider().overlay(Color.white.opacity(0.08))
                        mockupCheckRow("Run Immediately", checked: true, highlighted: false)
                    }
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(14)

            default:
                // Step 4: Search "FuelTrax" -> "Show Start Recommendation"
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").font(.caption2).foregroundStyle(Color.fuelYellow)
                            Text("FuelTrax").font(.caption.weight(.bold)).foregroundStyle(.white)
                            Spacer()
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.11), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.fuelYellow.opacity(0.7), lineWidth: 1.2))

                        Circle()
                            .fill(accentGreen)
                            .frame(width: 30, height: 30)
                            .overlay(Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Color.fuelInk))
                    }

                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.fuelYellow)
                            .frame(width: 34, height: 34)
                            .overlay(Image(systemName: "fuelpump.fill").font(.subheadline).foregroundStyle(Color.fuelInk))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show Start Recommendation")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                            Text("FuelTrax · Tap to add")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(Color.fuelYellow)
                    }
                    .padding(12)
                    .background(Color.fuelYellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.fuelYellow, lineWidth: 1.5))

                    Label("Tap ✓ to save your automation", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accentGreen)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }
                .padding(14)
            }
        }
    }

    private func mockupCheckRow(_ title: String, checked: Bool, highlighted: Bool) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(highlighted ? .bold : .medium))
                .foregroundStyle(highlighted ? .white : .white.opacity(0.52))
            Spacer()
            if checked {
                Image(systemName: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(highlighted ? Color.fuelYellow : .blue)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(highlighted ? Color.fuelYellow.opacity(0.85) : Color.clear, lineWidth: 1.2)
        )
    }
}
