import SwiftUI
import FuelCore
import FuelReports

struct FillUpHistoryView: View {
    @EnvironmentObject private var store: GarageStore
    let vehicleID: UUID
    @State private var adding = false
    @State private var editing: FillUp?
    var body: some View {
        let entries = store.fills.filter { $0.vehicleID == vehicleID }.sorted { $0.date > $1.date }
        let canModify = store.vehicle(vehicleID)?.archived == false
        List {
            if canModify {
                Section {
                    Button("Log Fill-Up") { adding = true }
                    NavigationLink("Learn My Car") { LearnMyCarView(vehicleID: vehicleID) }
                }
            }
            Section("History") {
                if entries.isEmpty { Text("No fill-ups recorded.").foregroundStyle(.secondary) }
                ForEach(entries) { fill in
                    Button {
                        if canModify { editing = fill }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                LabeledContent(fill.date.formatted(date: .abbreviated, time: .omitted),
                                               value: fill.litres == nil ? ReportFormat.quantity(fill.centsPerLitre, unit: "c/L") :
                                                ReportFormat.dollars(fill.total))
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                let kind = fill.litres == nil ? "Price update" : fill.full ? "Full tank" : "Partial fill"
                                Text(kind + " · " + fill.date.formatted(date: .omitted, time: .shortened))
                                if fill.litres != nil {
                                    Text(ReportFormat.quantity(fill.litres, unit: "L") + " · " +
                                         (fill.centsPerLitre == nil ? "Price needed" : ReportFormat.quantity(fill.centsPerLitre, unit: "c/L")))
                                }
                                if let odometer = fill.odometer { Text("Odometer " + ReportFormat.quantity(odometer, unit: "km")) }
                            }
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(.vertical, 3)
                            if canModify {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 4)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(canModify ? "Tap to edit or swipe to delete" : "")
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button("Delete", role: .destructive) {
                            store.delete(fill)
                        }
                        if canModify {
                            Button("Edit") {
                                editing = fill
                            }
                            .tint(Color.fuelAction)
                        }
                    }
                }
            }
        }.navigationTitle("Fuel history")
        .fullScreenCover(isPresented: $adding) { FillUpForm(vehicleID: vehicleID) }
        .fullScreenCover(item: $editing) { fill in FillUpForm(vehicleID: vehicleID, existing: fill) }
    }
}
