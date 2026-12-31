import SwiftUI

struct OnboardingProStep: View {
    let onFinish: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("You’ve unlocked 3 days of Pro.")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                featureGroup("Free includes", description: "Record drives, keep multiple cars, edit receipts and track daily fuel costs and fill-ups.")
                Divider()
                featureGroup("Pro adds", description: "Detailed reports, CSV export, receipt scanning and custom dongle profiles. Learn My Car, budgets, drive planning and alternate app icons are also included.")
                DisclosureGroup("What if I buy Pro?") {
                    Text("In Australia, a one-time A$19.99 purchase covers the current major version and the next five. You can extend coverage by two major versions for A$5.99. Purchased features stay unlocked.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
                Text("No payment required. No subscription. After 3 days, FuelTrax automatically returns to Free unless you choose to buy Pro.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 550, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupActions(primary: "Start Using FuelTrax", continueID: "onboardingFinish", onContinue: onFinish)
        }
    }

    private func featureGroup(_ title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Text(description).font(.body).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
