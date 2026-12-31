import SwiftUI
import FuelCore
import FuelIntegrations

private enum GarageTool: String, CaseIterable, Identifiable {
    case planner = "Trip Planner"
    case budgets = "Fuel Budgets"
    case commutes = "Commute Comparison"
    case learn = "Learn My Car"
    case scanner = "Receipt Scanner"
    case dongle = "Dongle Tools"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .planner: "road.lanes"
        case .budgets: "wallet.pass"
        case .commutes: "arrow.left.arrow.right"
        case .learn: "fuelpump"
        case .scanner: "document.viewfinder"
        case .dongle: "cable.connector"
        }
    }
    var explanation: String {
        switch self {
        case .planner: "Estimate the fuel cost before you leave."
        case .budgets: "Track spend against a monthly limit."
        case .commutes: "Compare drives that share a trip tag."
        case .learn: "Measure fuel use between full tanks."
        case .scanner: "Read a fuel receipt into a fill-up."
        case .dongle: "Pair an adapter and check its readings."
        }
    }
}

struct ToolsView: View {
    @EnvironmentObject private var garage: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scanner = false

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                LazyVGrid(columns: toolColumns(width: bounds.size.width),
                          alignment: .leading, spacing: 12) {
                    ForEach(GarageTool.allCases) { tool in
                        if tool == .scanner {
                            Button {
                                scanner = true
                            } label: {
                                tile(tool)
                            }
                            .accessibilityHint(tool.explanation)
                        } else {
                            NavigationLink(value: tool) { tile(tool) }
                                .accessibilityHint(tool.explanation)
                        }
                    }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 680).padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Tools")
        .navigationDestination(for: GarageTool.self) { tool in
            switch tool {
            case .planner: PlannerView(vehicleID: runtime.filter)
            case .budgets: BudgetView(vehicleID: runtime.filter)
            case .commutes: CommuteView(vehicleID: runtime.filter)
            case .learn: LearnMyCarView(vehicleID: runtime.filter)
            case .dongle: DongleToolsView()
            case .scanner: FillUpForm(vehicleID: runtime.filter, scannerFirst: true)
            }
        }
        .fullScreenCover(isPresented: $scanner) { FillUpForm(vehicleID: runtime.filter, scannerFirst: true) }
    }

    private func toolColumns(width: CGFloat) -> [GridItem] {
        let count = typeSize.isAccessibilitySize || width < 328 ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: count)
    }

    private func tile(_ tool: GarageTool) -> some View {
        let featured = tool == .planner
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Image(systemName: tool.symbol)
                    .font(.title2.weight(.medium))
                    .foregroundStyle(featured ? Color.fuelYellow : Color.fuelAction)
                Spacer()
            }
            .padding(.bottom, 6)
            Text(tool.rawValue)
                .font(.headline)
                .foregroundStyle(featured ? Color.white : .primary)
            Text(tool.explanation)
                .font(.subheadline)
                .foregroundStyle(featured ? Color.white.opacity(0.82) : Color.primary.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 0 : 156, maxHeight: .infinity, alignment: .topLeading)
        .background(featured ? Color.fuelInk : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tool.rawValue)
    }
}

struct DongleToolsView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @State private var adding = false

    var body: some View {
        List {
            Text("Choose your car to pair a compatible adapter and check which fuel readings it can supply.")
                .font(.subheadline).foregroundStyle(.secondary).listRowBackground(Color.clear)
            Section("Vehicles") {
                ForEach(store.activeVehicles) { vehicle in
                    NavigationLink {
                        if vehicle.mode == .dongle {
                            PairingView(controller: runtime.tracker, vehicleID: vehicle.id)
                        } else {
                            VehicleDetail(id: vehicle.id, tracking: runtime.tracker)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            VehicleArtwork(vehicle: vehicle, size: 41, style: .thumbnail)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(vehicle.name)
                                if vehicle.mode != .dongle {
                                    Text("Choose Pair Dongle in fuel settings.").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if store.activeVehicles.isEmpty { Button("Add Vehicle", systemImage: "plus") { adding = true } }
            }
        }
        .navigationTitle("Dongle Tools")
        .sheet(isPresented: $adding) { VehicleForm() }
    }
}
