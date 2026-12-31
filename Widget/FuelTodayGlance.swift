import FuelIntegrations
import SwiftUI

/// Deprecated background-free presentation previously used for CarPlay glanceables and StandBy.
@available(*, deprecated, message: "CarPlay glanceables Fuel Today presentation is deprecated; use CompactDriveActivity Live Activity on CarPlay.")
struct FuelTodayGlance: View {
    let vehicleName: String?
    let isDemo: Bool
    let totals: FuelDisplayTotals?
    let unavailable: Bool

    private var heading: String {
        let subject = vehicleName.map { "Today · " + $0 } ?? "Fuel today"
        return isDemo ? "Demo · " + subject : subject
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(heading)
                .font(.headline)
                .lineLimit(1)
            Spacer(minLength: 2)
            if unavailable {
                status("No fuel data yet")
            } else if let totals {
                if totals.tripCount == 0 || totals.missingCost < totals.tripCount {
                    Text(totals.costLabel)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityLabel("Fuel spend, " + totals.costLabel)
                } else {
                    status(totals.costLabel)
                }
                if let qualifier = totals.qualifier {
                    Text(qualifier).font(.subheadline.weight(.semibold))
                }
                Text(totals.tripCount == 0 ? "No drives today" : totals.distanceLabel)
                    .font(.body.monospacedDigit())
            } else {
                status("Car unavailable")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(.primary)
        .accessibilityElement(children: .combine)
    }

    private func status(_ text: String) -> some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .lineLimit(2)
            .minimumScaleFactor(0.85)
    }
}
