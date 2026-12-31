import FuelIntegrations
import SwiftUI
import UIKit
import WidgetKit

/// The shallow CarPlay Dashboard tile and the small Smart Stack activity.
struct CompactDriveActivity: View {
    let drive: FuelDisplayDrive
    let isDemo: Bool
    let stale: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title) private var amountSize: CGFloat = 38
    @ScaledMetric(relativeTo: .caption) private var labelSize: CGFloat = 13

    private var daylight: Bool { scheme == .light }
    private var surface: Color {
        daylight ? Color(red: 0.972, green: 0.965, blue: 0.937) : Color(red: 0.105, green: 0.12, blue: 0.115)
    }
    private var ink: Color { daylight ? Color(red: 0.13, green: 0.14, blue: 0.13) : .white }
    private var quietInk: Color { daylight ? Color(white: 0.30) : Color(white: 0.82) }
    private var accent: Color {
        daylight ? Color(red: 0.64, green: 0.28, blue: 0.04) : Color(red: 1, green: 0.82, blue: 0.22)
    }
    private var approveGreen: Color {
        daylight ? Color(red: 0.10, green: 0.52, blue: 0.24) : Color(red: 0.24, green: 0.84, blue: 0.44)
    }
    private var costCaption: String {
        if stale {
            return drive.fuelSource == "Estimated" || drive.fuelSource == "Automatic estimate" || drive.fuelSource == "Dynamic estimate" || drive.fuelSource == "Towing estimate" || drive.fuelSource == "Partly estimated" ? "Last estimate" : "Last reading"
        }
        guard drive.cost != nil else { return "Trip cost" }
        switch drive.fuelSource {
        case "Estimated", "Automatic estimate", "Dynamic estimate", "Towing estimate": return "Est. trip cost"
        case "Partly estimated": return "Partly estimated"
        case "Incomplete": return "Partial reading"
        case "Manual": return "Manual entry"
        default: return "Trip cost"
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let inset = min(14, max(8, size.width * 0.052))
            let verticalInset = min(11, max(5, size.height * 0.086))
            let label = min(labelSize, max(10, size.height * 0.16), 18)
            let amount = min(amountSize, max(18, size.height * 0.41))
            let wide = size.width >= 1.55 * size.height
            let artWidth = max(0, min(size.width * 0.37, (size.height - 2 * verticalInset - label * 1.3) * 1.65))
            let image = drive.appearance.flatMap { SavedVehicleArtwork.thumbnail(for: $0) }

            let activeFuelStop: FuelStopPrompt? = drive.fuelStop
                ?? drive.fuelStopID.map {
                    FuelStopPrompt(id: $0, phase: .suggested, station: "Fuel station",
                                   suggestedCentsPerLitre: drive.lastPumpPrice, fuelType: "Fuel")
                }

            if let stop = activeFuelStop {
                let innerHeight = max(54, size.height - 2 * verticalInset)
                let topHeight = max(20, innerHeight * 0.32)
                let bottomHeight = max(30, innerHeight - topHeight - 3)
                VStack(alignment: .leading, spacing: 2) {
                    fuelStopTopThird(image: image, height: topHeight, baseLabel: label)
                        .frame(height: topHeight)
                    Rectangle()
                        .fill(ink.opacity(0.14))
                        .frame(height: 1)
                    fuelStopBottomTwoThirds(stop: stop, height: bottomHeight, baseLabel: label)
                        .frame(maxWidth: .infinity, maxHeight: bottomHeight, alignment: .leading)
                }
                .padding(.horizontal, inset)
                .padding(.vertical, verticalInset)
                .frame(width: size.width, height: size.height, alignment: .leading)
                .foregroundStyle(ink)
                .transition(.opacity)
            } else if let nav = drive.navigation {
                navigationCarPlayTile(nav: nav, size: size, inset: inset, verticalInset: verticalInset, label: label)
                    .transition(.opacity)
            } else {
            VStack(alignment: .leading, spacing: 1) {
                if wide, size.width >= 150, !typeSize.isAccessibilitySize, image != nil || drive.distanceKnown {
                    ViewThatFits(in: .horizontal) {
                        wideReadout(label: label, amount: amount, image: image, artWidth: artWidth)
                        readout(label: label, amount: amount)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else {
                    readout(label: label, amount: amount,
                            squareArtwork: !wide && !typeSize.isAccessibilitySize ? image : nil)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                HStack(spacing: 4) {
                    Text(costCaption)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    if let start = drive.startedAt {
                        Image(systemName: "clock")
                            .accessibilityLabel("Elapsed time")
                        Text(timerInterval: start...Date.distantFuture, countsDown: false)
                            .monospacedDigit().multilineTextAlignment(.trailing)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(width: label * 3.8, alignment: .trailing)
                    }
                }
                .font(.system(size: label, weight: .medium))
                .foregroundStyle(quietInk)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, inset)
            .padding(.vertical, verticalInset)
            .frame(width: size.width, height: size.height, alignment: .leading)
            }
        }
        .background(surface)
        .activityBackgroundTint(surface)
        .animation(.smooth(duration: 0.28), value: drive.fuelStop?.phase)
        .animation(.smooth(duration: 0.28), value: drive.fuelStopID)
        .animation(.smooth(duration: 0.25), value: drive.navigation?.instruction)
    }

    /// CarPlay turn-by-turn layout: left 3/4 directions, right 1/4 compact fuel stats square.
    private func navigationCarPlayTile(nav: StationNavigationPrompt, size: CGSize,
                                       inset: CGFloat, verticalInset: CGFloat, label: CGFloat) -> some View {
        let usableWidth = max(120, size.width - inset * 2 - 8)
        let leftWidth = usableWidth * 0.73
        let rightWidth = usableWidth * 0.27
        let innerHeight = max(50, size.height - verticalInset * 2)

        return HStack(spacing: 8) {
            // Left 3/4: Turn-by-turn directions
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: nav.maneuverSymbol)
                        .font(.system(size: max(16, min(26, innerHeight * 0.34)), weight: .bold))
                        .foregroundStyle(accent)
                    Text(nav.turnDistanceLabel)
                        .font(.system(size: max(15, min(24, innerHeight * 0.30)), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                    Spacer(minLength: 0)
                }
                Text(nav.instruction)
                    .font(.system(size: max(11, min(16, label * 1.1)), weight: .semibold))
                    .foregroundStyle(ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: "fuelpump.fill")
                        .font(.system(size: max(9, label * 0.85), weight: .semibold))
                        .foregroundStyle(approveGreen)
                    Text("\(nav.stationName) · \(nav.etaLabel)")
                        .font(.system(size: max(9, label * 0.88), weight: .medium))
                        .foregroundStyle(quietInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .frame(width: leftWidth, height: innerHeight, alignment: .topLeading)

            // Right 1/4: Compact fuel stats square
            VStack(alignment: .center, spacing: 2) {
                HStack(spacing: 3) {
                    Circle()
                        .fill(stale ? quietInk : approveGreen)
                        .frame(width: 5, height: 5)
                    Text("FUEL")
                        .font(.system(size: max(8, label * 0.68), weight: .bold))
                        .foregroundStyle(quietInk)
                }
                Text(drive.cost.map(FuelDisplayTotals.money) ?? "—")
                    .font(.system(size: max(12, min(18, innerHeight * 0.24)), weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if let litres = drive.litres {
                    Text(String(format: "%.1f L", litres))
                        .font(.system(size: max(9, label * 0.8), weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(ink)
                        .lineLimit(1)
                } else {
                    Text(drive.distanceLabel)
                        .font(.system(size: max(9, label * 0.78), weight: .medium))
                        .foregroundStyle(quietInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(5)
            .frame(width: rightWidth, height: min(innerHeight, rightWidth * 1.15), alignment: .center)
            .background(ink.opacity(daylight ? 0.06 : 0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(.horizontal, inset)
        .padding(.vertical, verticalInset)
        .frame(width: size.width, height: size.height, alignment: .leading)
    }

    private func fuelStopTopThird(image: UIImage?, height: CGFloat, baseLabel: CGFloat) -> some View {
        let smallFont = min(baseLabel * 0.88, max(9.5, height * 0.44))
        let costFont = min(baseLabel * 1.05, max(10.5, height * 0.54))
        return HStack(spacing: 5) {
            Image(systemName: "fuelpump.fill")
                .font(.system(size: smallFont, weight: .semibold))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            if let image {
                artwork(image)
                    .frame(width: max(22, height * 1.45), height: max(14, height * 0.92))
            } else {
                WidgetVehicleMark(appearance: drive.appearance, width: max(20, height * 1.15))
            }
            Text(isDemo ? "Demo · \(drive.vehicle)" : drive.vehicle)
                .font(.system(size: smallFont, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 3)
            Text(drive.costLabel)
                .font(.system(size: costFont, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(daylight ? ink : accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let start = drive.startedAt {
                HStack(spacing: 2) {
                    Image(systemName: "clock")
                        .accessibilityHidden(true)
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(minWidth: smallFont * 3.2, alignment: .trailing)
                }
                .font(.system(size: smallFont * 0.92, weight: .medium))
                .foregroundStyle(quietInk)
            }
        }
    }

    @ViewBuilder
    private func fuelStopBottomTwoThirds(stop: FuelStopPrompt, height: CGFloat, baseLabel: CGFloat) -> some View {
        let titleSize = min(baseLabel * 1.12, max(10.5, height * 0.27))
        let bodySize = min(baseLabel * 0.92, max(9.0, height * 0.21))
        switch stop.phase {
        case .suggested:
            let priceSegment = stop.pricePerLitreLabel
                .map { "Suggested fuel price: \($0) for \(stop.fuelType), check iPhone to approve." }
                ?? "Suggested fuel price: unavailable for \(stop.fuelType), check iPhone to approve."
            VStack(alignment: .leading, spacing: 1.5) {
                Text("Log a fill-up?")
                    .font(.system(size: titleSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("We've detected a possible fuel fill-up here.")
                    .font(.system(size: bodySize, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(priceSegment)
                    .font(.system(size: bodySize, weight: .regular))
                    .foregroundStyle(quietInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .enteringOnPhone:
            let iconSize = min(baseLabel * 1.35, max(13, height * 0.34))
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "fuelpump.fill")
                        .foregroundStyle(accent)
                    Image(systemName: "arrow.right")
                        .font(.system(size: iconSize * 0.62, weight: .bold))
                        .foregroundStyle(quietInk)
                    Image(systemName: "iphone")
                        .foregroundStyle(ink)
                }
                .font(.system(size: iconSize, weight: .semibold))
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Continue on iPhone")
                        .font(.system(size: titleSize * 1.05, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(stop.pricePerLitreLabel.map { "\($0) · \(stop.fuelType)" } ?? "Entering fill-up details on iPhone")
                        .font(.system(size: bodySize, weight: .medium))
                        .foregroundStyle(quietInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .approved:
            let checkSize = min(baseLabel * 1.5, max(14, height * 0.40))
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: checkSize, weight: .bold))
                Text("All good!")
                    .font(.system(size: titleSize * 1.18, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(approveGreen)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func wideReadout(label: CGFloat, amount: CGFloat, image: UIImage?, artWidth: CGFloat) -> some View {
        HStack(spacing: 5) {
            readout(label: label, amount: amount)
                .fixedSize(horizontal: true, vertical: false)
            if let image {
                let minimum = min(46, artWidth)
                artwork(image)
                    .frame(minWidth: minimum, idealWidth: minimum, maxWidth: artWidth)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Distance").font(.system(size: label))
                    Text(drive.distanceLabel)
                        .font(.system(size: label * 1.18, weight: .semibold))
                        .monospacedDigit()
                }
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(quietInk)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func readout(label: CGFloat, amount: CGFloat, squareArtwork: UIImage? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "fuelpump.fill")
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)
                Text(isDemo ? "Demo · \(drive.vehicle)" : drive.vehicle)
                    .lineLimit(1)
            }
            .font(.system(size: label, weight: .semibold))
            .foregroundStyle(ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isDemo ? "Demo, \(drive.status), \(drive.vehicle)" : "\(drive.status), \(drive.vehicle)")

            if let squareArtwork {
                artwork(squareArtwork)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 2)
            } else {
                Spacer(minLength: 0)
            }
            Text(drive.costLabel)
                .font(.system(size: drive.cost == nil ? amount * 0.61 : amount, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(daylight ? ink : accent)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .accessibilityLabel("\(costCaption), \(drive.costLabel)")
        }
    }

    private func artwork(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
