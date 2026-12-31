import ActivityKit
import FuelIntegrations
import FuelCore
import SwiftUI
import WidgetKit

enum InstrumentColor {
    static let charcoal = Color(red: 0.105, green: 0.12, blue: 0.115)
    static let yellow = Color(red: 1, green: 0.82, blue: 0.22)
    static let orange = Color(red: 1, green: 0.56, blue: 0.20)
    static let stop = Color(red: 0.70, green: 0.14, blue: 0.17)
    static let approveGreen = Color(red: 0.13, green: 0.60, blue: 0.31)
    static let confirmGreen = Color(red: 0.24, green: 0.84, blue: 0.44)
    static let neutralGrey = Color(white: 0.30)
}

private struct FuelMark: View {
    var body: some View {
        Image(systemName: "fuelpump.fill")
            .font(.body.weight(.semibold))
            .foregroundStyle(InstrumentColor.yellow)
            .accessibilityLabel("FuelTrax")
    }
}

private struct ActivityBrand: View {
    private static let mark = FuelActivityBrand.markURL.flatMap { UIImage(contentsOfFile: $0.path) }

    var body: some View {
        HStack(spacing: 5) {
            if let mark = Self.mark {
                Image(uiImage: mark).resizable().scaledToFit().frame(width: 20, height: 20)
                    .accessibilityHidden(true)
            }
            Text("FuelTrax").font(.caption.bold()).foregroundStyle(InstrumentColor.yellow)
        }
    }
}

/// The extension reads a bounded static thumbnail. Compact Island regions keep the app mark.
struct WidgetVehicleMark: View {
    let appearance: VehicleAppearance?
    let width: CGFloat
    var fullColor = true

    var body: some View {
        Group {
            if fullColor, let appearance, let image = SavedVehicleArtwork.thumbnail(for: appearance) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "car.side.fill")
                    .foregroundStyle(fullColor ? InstrumentColor.yellow : .primary)
                    .widgetAccentable()
            }
        }
        .frame(width: width, height: width * 0.65)
        .accessibilityHidden(true)
    }
}

private struct RecordingMark: View {
    var body: some View {
        FuelMark().overlay(alignment: .topTrailing) {
            Circle().fill(InstrumentColor.orange)
                .frame(width: 6, height: 6)
                .overlay { Circle().stroke(.black, lineWidth: 1) }
                .offset(x: 3, y: -2)
        }
        .accessibilityLabel("FuelTrax recording")
    }
}

private struct DurationText: View {
    let start: Date?

    var body: some View {
        if let start {
            Text(timerInterval: start...Date.distantFuture, countsDown: false)
                .monospacedDigit()
                .lineLimit(1)
                .multilineTextAlignment(.leading)
        } else {
            Text("Recording")
        }
    }
}

private struct RecordingStatus: View {
    let isDemo: Bool
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(InstrumentColor.orange).frame(width: 6, height: 6)
            Text(isDemo ? "Demo · Recording" : "Recording")
                .font(.caption.weight(.medium))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StopDriveButton: View {
    let driveID: UUID
    let isDemo: Bool

    var body: some View {
        Button(intent: StopDisplayedDriveIntent(driveID: driveID, isDemo: isDemo)) {
            Text("Stop Driving")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .buttonStyle(.borderedProminent)
        .tint(InstrumentColor.stop)
        .foregroundStyle(.white)
        .accessibilityLabel("Stop Driving")
    }
}

private struct DriveMetrics: View {
    let drive: FuelDisplayDrive
    let includeFuel: Bool

    private func metric<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            value()
                .font(.subheadline.weight(.semibold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            Text(title).font(.caption2).foregroundStyle(.white.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            metric("Distance") { Text(drive.distanceLabel) }
            metric("Duration") { DurationText(start: drive.startedAt) }
            if includeFuel { metric("Fuel used") { Text(drive.fuelLabel) } }
        }
    }
}

private struct DriveCost: View {
    let drive: FuelDisplayDrive
    let stale: Bool
    var compact = false
    private var source: String? {
        if stale {
            return drive.fuelSource == "Estimated" || drive.fuelSource == "Automatic estimate" || drive.fuelSource == "Dynamic estimate" || drive.fuelSource == "Towing estimate"
                || drive.fuelSource == "Partly estimated" ? "Last estimate" : "Last available reading"
        }
        switch drive.fuelSource {
        case "Vehicle": return "Vehicle data"
        case "Estimated": return "Estimated"
        case "Dynamic estimate": return "Automatic estimate"
        case "Incomplete": return "Incomplete vehicle data"
        case "Unknown", nil: return nil
        default: return drive.fuelSource
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(drive.costLabel)
                .font(.system(drive.cost == nil ? .headline : (compact ? .title2 : .largeTitle), design: .rounded, weight: .bold))
                .foregroundStyle(InstrumentColor.yellow)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityLabel("Trip cost, " + drive.costLabel)
            if let source {
                Text(source)
                    .font(.caption).foregroundStyle(.white.secondary).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct FuelStopActions: View {
    let stop: FuelStopPrompt

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Link(destination: stop.enterURL) {
                HStack(spacing: 6) {
                    Text("Enter total price or L filled-up")
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.right")
                        .font(.caption.weight(.bold))
                }
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .tint(InstrumentColor.approveGreen)
            .foregroundStyle(.white)

            HStack(spacing: 6) {
                Button(intent: ApproveFuelStopLaterIntent(stop.id)) {
                    Label("Approve and enter later", systemImage: "clock")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity, minHeight: 26)
                }
                .buttonStyle(.borderedProminent)
                .tint(InstrumentColor.neutralGrey)
                .foregroundStyle(.white)

                Button(intent: DismissFuelStopIntent(stop.id)) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(minWidth: 26, minHeight: 26)
                }
                .buttonStyle(.borderedProminent)
                .tint(InstrumentColor.stop)
                .foregroundStyle(.white)
                .accessibilityLabel("Dismiss fill-up")
            }
        }
    }
}

private struct FuelStopLiveActivityPrompt: View {
    let stop: FuelStopPrompt

    private var suggestedPriceLine: String {
        if let price = stop.pricePerLitreLabel {
            return "Suggested price for \(stop.fuelType): \(price)"
        }
        return "Suggested price for \(stop.fuelType): check pump price"
    }

    var body: some View {
        switch stop.phase {
        case .approved:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3.weight(.bold))
                Text("All good!")
                    .font(.system(.title3, design: .rounded, weight: .bold))
            }
            .foregroundStyle(InstrumentColor.confirmGreen)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)

        case .suggested, .enteringOnPhone:
            VStack(alignment: .leading, spacing: 5) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Approve fill-up?")
                        .font(.subheadline.bold())
                    Text(suggestedPriceLine)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                FuelStopActions(stop: stop)
            }
        }
    }
}

private struct DriveActivityTopThirdSummary: View {
    let drive: FuelDisplayDrive
    let isDemo: Bool

    var body: some View {
        HStack(spacing: 6) {
            FuelMark()
                .font(.caption.weight(.semibold))
            WidgetVehicleMark(appearance: drive.appearance, width: 26)
            Text(isDemo ? "Demo · \(drive.vehicle)" : drive.vehicle)
                .font(.caption.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text(drive.costLabel)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(InstrumentColor.yellow)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text("·")
                .font(.caption2)
                .foregroundStyle(.white.secondary)
            DurationText(start: drive.startedAt)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white.secondary)
        }
    }
}

private extension FuelDisplayDrive {
    var resolvedFuelStop: FuelStopPrompt? {
        fuelStop ?? fuelStopID.map {
            FuelStopPrompt(id: $0, phase: .suggested, station: "Fuel station",
                           suggestedCentsPerLitre: lastPumpPrice, fuelType: "Fuel")
        }
    }
}

private extension WidgetConfiguration {
    func withSupplementalFamiliesIfAvailable() -> some WidgetConfiguration {
        if #available(iOS 18.0, *) {
            return supplementalActivityFamilies([.small, .medium])
        } else {
            return self
        }
    }
}

@available(iOS 18.0, *)
private struct ActivityFamilyReader<Content: View>: View {
    @Environment(\.activityFamily) private var family
    let content: (Bool) -> Content

    var body: some View {
        content(family == .small)
    }
}

private struct DriveActivityView: View {
    let context: ActivityViewContext<DriveActivityAttributes>
    @Environment(\.dynamicTypeSize) private var typeSize
    private var drive: FuelDisplayDrive { context.state.drive }

    var body: some View {
        if #available(iOS 18.0, *) {
            ActivityFamilyReader { isSmall in
                activityBody(isSmall: isSmall)
            }
        } else {
            activityBody(isSmall: false)
        }
    }

    @ViewBuilder
    private func activityBody(isSmall: Bool) -> some View {
        if isSmall {
            CompactDriveActivity(drive: drive, isDemo: context.attributes.isDemo, stale: context.isStale)
        } else if let stop = drive.resolvedFuelStop {
            VStack(alignment: .leading, spacing: 6) {
                DriveActivityTopThirdSummary(drive: drive, isDemo: context.attributes.isDemo)
                Rectangle()
                    .fill(.white.opacity(0.14))
                    .frame(height: 1)
                FuelStopLiveActivityPrompt(stop: stop)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .activityBackgroundTint(InstrumentColor.charcoal)
            .animation(.smooth(duration: 0.28), value: stop.phase)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ActivityBrand()
                HStack(spacing: 8) {
                    WidgetVehicleMark(appearance: drive.appearance, width: 36)
                    Text(drive.vehicle).font(.subheadline.bold()).lineLimit(1)
                    Spacer(minLength: 2)
                    RecordingStatus(isDemo: context.attributes.isDemo)
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    DriveCost(drive: drive, stale: context.isStale)
                    Spacer(minLength: 0)
                    StopDriveButton(driveID: drive.id, isDemo: context.attributes.isDemo)
                }
                DriveMetrics(drive: drive, includeFuel: !typeSize.isAccessibilitySize)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .activityBackgroundTint(InstrumentColor.charcoal)
        }
    }
}

struct FuelLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DriveActivityAttributes.self) { context in
            DriveActivityView(context: context)
                .activitySystemActionForegroundColor(InstrumentColor.yellow)
                .widgetURL(context.state.drive.fuelStopURL ?? context.state.drive.drivingURL(isDemo: context.attributes.isDemo))
        } dynamicIsland: { context in
            let drive = context.state.drive
            let demo = context.attributes.isDemo
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        WidgetVehicleMark(appearance: drive.appearance, width: 31)
                        Text(demo ? "Demo · \(drive.vehicle)" : drive.vehicle)
                            .font(.caption.weight(.semibold)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RecordingStatus(isDemo: false)
                        .padding(.trailing, 5)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let stop = drive.resolvedFuelStop {
                        FuelStopLiveActivityPrompt(stop: stop)
                            .padding(.horizontal, 2)
                    } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            DriveCost(drive: drive, stale: context.isStale, compact: true)
                            Spacer(minLength: 0)
                            StopDriveButton(driveID: drive.id, isDemo: demo)
                        }
                        DriveMetrics(drive: drive, includeFuel: true)
                    }
                    .padding(.horizontal, 2)
                    }
                }
            } compactLeading: {
                FuelMark()
            } compactTrailing: {
                if let cost = drive.cost {
                    Text(FuelDisplayTotals.money(cost)).font(.caption.weight(.semibold))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    DurationText(start: drive.startedAt).font(.caption2.weight(.semibold))
                        .frame(maxWidth: 46, alignment: .leading)
                }
            } minimal: {
                RecordingMark()
            }
            .keylineTint(InstrumentColor.yellow)
            .widgetURL(drive.fuelStopURL ?? drive.drivingURL(isDemo: demo))
        }
        .withSupplementalFamiliesIfAvailable()
    }
}

@main
struct FuelWidgetBundle: WidgetBundle {
    var body: some Widget {
        FuelTodayWidget()
        FuelLiveActivity()
        StartRecommendationWidget()
    }
}

private struct StartRecommendationControls: View {
    let context: ActivityViewContext<StartRecommendation>
    private var vehicleControls: some View {
        HStack(spacing: 6) {
            Button(intent: RecommendationButtonIntent(.cycle, session: context.attributes.session, vehicleID: context.state.selected?.id)) {
                Label(context.state.selected?.name ?? "Unassigned", systemImage: "car.side.fill")
                    .lineLimit(1)
            }
            .disabled(context.state.recent.isEmpty)
            .accessibilityHint("Select the next recent vehicle")
            Link("More", destination: context.attributes.pickerURL)
        }
    }

    private var tripControls: some View {
        HStack(spacing: 6) {
            Button(intent: RecommendationButtonIntent(.dismiss, session: context.attributes.session)) {
                Image(systemName: "xmark").frame(minWidth: 24, minHeight: 28)
            }
            .accessibilityLabel("Dismiss")
            Button(intent: RecommendationButtonIntent(.play, session: context.attributes.session, vehicleID: context.state.selected?.id)) {
                Label("Start trip now", systemImage: "play.fill")
                    .labelStyle(.titleAndIcon)
                    .frame(minHeight: 28)
            }
            .tint(InstrumentColor.yellow).foregroundStyle(.black)
            .buttonStyle(.borderedProminent)
        }
    }

    var body: some View {
        if context.isStale {
            Text("Start recommendation expired.").font(.caption)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    vehicleControls.fixedSize()
                    Spacer(minLength: 0)
                    tripControls.fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    vehicleControls
                    tripControls.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
        }
    }
}

private struct StartRecommendationWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StartRecommendation.self) { context in
            StartRecommendationCard(context: context)
                .activityBackgroundTint(InstrumentColor.charcoal)
                .activitySystemActionForegroundColor(InstrumentColor.yellow)
                .widgetURL(context.attributes.pickerURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { ActivityBrand() }
                DynamicIslandExpandedRegion(.center) { Text("Trip hasn't started. Start now?") }
                DynamicIslandExpandedRegion(.bottom) { StartRecommendationControls(context: context) }
            } compactLeading: { FuelMark() } compactTrailing: { Image(systemName: "play") } minimal: { FuelMark() }
            .widgetURL(context.attributes.pickerURL)
        }
        .withSupplementalFamiliesIfAvailable()
    }
}

private struct StartRecommendationCard: View {
    let context: ActivityViewContext<StartRecommendation>
    var body: some View {
        if #available(iOS 18.0, *) {
            ActivityFamilyReader { isSmall in
                cardBody(isSmall: isSmall)
            }
        } else {
            cardBody(isSmall: false)
        }
    }

    private func cardBody(isSmall: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ActivityBrand()
            Text("Trip hasn't started. Start now?").font(.headline)
            if isSmall {
                Text("Check your iPhone to start FuelTrax.").font(.subheadline)
            } else {
                StartRecommendationControls(context: context)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
}
