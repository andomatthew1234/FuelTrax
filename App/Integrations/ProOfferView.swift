import FuelIntegrations
import SwiftUI

struct ProOfferView: View {
    var isDemo = false
    @ObservedObject private var store = PurchaseStore.shared

    var body: some View {
        List {
            Section {
                if let owned = store.coverage(isDemo: isDemo) {
                    LabeledContent("Purchased versions", value: "v\(owned.first)–v\(owned.last)")
                } else if !isDemo, let trial = store.activeTrial {
                    LabeledContent("Trial ends") {
                        Text(trial.expiration, format: .dateTime.day().month(.abbreviated).hour().minute())
                    }
                }
                if let offered = store.offer(isDemo: isDemo) {
                    LabeledContent(offered.kind == .pro ? "Pro coverage" : "Extend coverage", value: offered.window)
                    if isDemo {
                        LabeledContent("Demo price", value: offered.kind == .pro ? "A$19.99" : "A$5.99")
                        Button("Simulate \(offered.window) purchase") {
                            Task { await store.buy(offered, isDemo: true) }
                        }
                    } else if let product = store.products[offered.id], store.ready {
                        Button("Buy \(offered.window) for \(product.displayPrice)") {
                            Task { await store.buy(offered, isDemo: false) }
                        }
                        .disabled(store.busy)
                    } else {
                        if store.ready {
                            Text("Price unavailable").foregroundStyle(.secondary)
                        } else {
                            ProgressView("Checking purchases…")
                        }
                        Button("Reload App Store price") { Task { await store.refresh() } }
                            .disabled(store.busy)
                    }
                } else {
                    Text("No additional coverage is available for your purchases.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(isDemo ? "Demo purchase" : "Your access")
            } footer: {
                if isDemo { Text("Purchases in the demo garage are simulated and free of charge.") }
            }

            Section("Included in Pro") {
                Text("Weekly, monthly, yearly and custom reports with CSV export")
                Text("Learn My Car, receipt scanning and custom sensor profiles")
                Text("Drive planning, budgets and commute comparisons")
                Text("Alternate app icons")
            }
            Section {
                if let owned = store.coverage(isDemo: isDemo) {
                    Text("Your purchase covers v\(owned.first)–v\(owned.last). Included features stay unlocked in later versions.")
                } else {
                    Text("A one-time Pro purchase covers the current major release and the next five. Included features stay unlocked.")
                }
            } header: {
                Text("Version coverage")
            } footer: {
                Text("Patch, bug-fix and compatibility releases don’t count toward your coverage.")
            }
            Section {
                if isDemo {
                    if !store.demoPurchased.isEmpty {
                        Button("Reset demo purchases") { store.resetDemo() }
                    }
                } else {
                    Button("Restore purchases") { Task { await store.restore() } }.disabled(store.busy)
                    if let message = store.message { Text(message).font(.footnote) }
                }
            }
        }
        .navigationTitle("FuelTrax Pro")
        .task { if !isDemo { await store.refresh() } }
    }
}
