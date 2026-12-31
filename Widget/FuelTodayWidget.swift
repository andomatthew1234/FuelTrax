import AppIntents
import FuelIntegrations
import SwiftUI
import WidgetKit

struct WidgetVehicle: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Vehicle"
    static var defaultQuery = WidgetVehicleQuery()
    var id: UUID
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct WidgetVehicleQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [WidgetVehicle] {
        choices().filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [WidgetVehicle] { choices() }

    private func choices() -> [WidgetVehicle] {
        (DisplaySnapshotFile.read()?.vehicles ?? []).map { WidgetVehicle(id: $0.id, name: $0.name) }
    }
}

struct FuelWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Fuel Today"
    static var description = IntentDescription("Leave Vehicle empty to include all cars in the household.")
    @Parameter(title: "Vehicle") var vehicle: WidgetVehicle?
}

struct FuelEntry: TimelineEntry {
    var date: Date
    var snapshot: FuelDisplaySnapshot
    var vehicle: WidgetVehicle?
    var unavailable: Bool = false

    static var galleryExample: Self {
        let now = Date.now
        let totals = FuelDisplayTotals(cost: 4.21, km: 24, tripCount: 1)
        let snapshot = FuelDisplaySnapshot(day: now, updated: now, vehicles: [], household: totals,
                                           active: nil, lastTrip: nil, isDemo: false)
        return Self(date: now, snapshot: snapshot, vehicle: nil)
    }
}

struct FuelWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FuelEntry {
        .galleryExample
    }
    func snapshot(for configuration: FuelWidgetConfiguration, in context: Context) async -> FuelEntry {
        let cached = DisplaySnapshotFile.read()
        if context.isPreview, cached == nil, configuration.vehicle == nil { return .galleryExample }
        return FuelEntry(date: .now, snapshot: cached ?? .empty, vehicle: configuration.vehicle, unavailable: cached == nil)
    }
    func timeline(for configuration: FuelWidgetConfiguration, in context: Context) async -> Timeline<FuelEntry> {
        let entry = await snapshot(for: configuration, in: context)
        let tomorrow = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: entry.date)?.end
            ?? entry.date.addingTimeInterval(86_400)
        return Timeline(entries: [entry], policy: .after(min(tomorrow, entry.date.addingTimeInterval(1800))))
    }
}

struct FuelWidgetView: View {
    let entry: FuelEntry
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var fullColor: Bool { renderingMode == .fullColor && showsBackground }
    private var ink: Color { fullColor ? .white : .primary }
    private var selectedVehicle: FuelDisplayVehicle? {
        guard let id = entry.vehicle?.id else { return nil }
        return entry.snapshot.vehicles.first { $0.id == id }
    }
    private var title: String {
        let name = selectedVehicle?.name ?? entry.vehicle?.name ?? "All cars"
        return entry.snapshot.isDemo ? "Demo · \(name)" : name
    }
    private var totals: FuelDisplayTotals? {
        entry.snapshot.today(vehicleID: entry.vehicle?.id, at: entry.date)
    }
    var body: some View {
        Group {
            if let drive = entry.snapshot.active {
                activeDriveSummary(drive)
            } else {
                homeScreenSummary
            }
        }
        .containerBackground(for: .widget) { InstrumentColor.charcoal }
        .widgetURL(entry.snapshot.active?.drivingURL(isDemo: entry.snapshot.isDemo)
                   ?? URL(string: "fueltrax://today" + (entry.vehicle.map { "?vehicle=\($0.id.uuidString)" } ?? "")))
    }

    private func activeDriveSummary(_ drive: FuelDisplayDrive) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(entry.snapshot.isDemo ? "Demo · Recording" : "Recording")
                .font(.caption.weight(.semibold))
                .foregroundStyle(ink.secondary)
            Text(drive.vehicle)
                .font(.headline)
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(drive.costLabel)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Button(intent: StopDisplayedDriveIntent(driveID: drive.id, isDemo: entry.snapshot.isDemo)) {
                Text("Stop Driving")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .tint(InstrumentColor.stop)
            .foregroundStyle(.white)
            .accessibilityLabel("Stop Driving")
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(ink)
    }

    private var homeScreenSummary: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if let vehicle = selectedVehicle {
                    WidgetVehicleMark(appearance: vehicle.appearance, width: 36, fullColor: fullColor)
                } else {
                    Image(systemName: "fuelpump.fill")
                        .foregroundStyle(fullColor ? InstrumentColor.yellow : ink)
                        .widgetAccentable().accessibilityHidden(true)
                }
                Text(title).lineLimit(2)
            }
            .font(.caption.weight(.semibold))
            Spacer(minLength: 3)
            if entry.unavailable {
                Text("Open FuelTrax").font(.headline)
                Text("See today’s fuel spend.").font(.caption)
                Spacer(minLength: 3)
            } else if let totals {
                Text(totals.costLabel)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(fullColor ? InstrumentColor.yellow : ink)
                    .widgetAccentable()
                    .lineLimit(2).minimumScaleFactor(0.8)
                if let qualifier = totals.qualifier { Text(qualifier).font(.caption.weight(.medium)) }
                Text(totals.distanceLabel).font(.subheadline.monospacedDigit())
                Spacer(minLength: 3)
                if entry.snapshot.updated != .distantPast {
                    Text("Updated \(entry.snapshot.updated, format: .dateTime.hour().minute())")
                        .font(.caption2)
                        .foregroundStyle(ink.secondary)
                        .accessibilityLabel("Updated \(entry.snapshot.updated.formatted(date: .abbreviated, time: .shortened))")
                }
            } else {
                Text("Choose a vehicle").font(.headline)
                Text("Edit this widget to select a car.").font(.caption)
                Spacer(minLength: 3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(ink)
        .accessibilityElement(children: .combine)
    }
}

private extension WidgetConfiguration {
    func disfavoredOnCarPlayIfAvailable() -> some WidgetConfiguration {
        if #available(iOS 26.0, *) {
            return disfavoredLocations([.carPlay], for: [.systemSmall])
        } else {
            return self
        }
    }
}

struct FuelTodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "FuelToday", intent: FuelWidgetConfiguration.self, provider: FuelWidgetProvider()) {
            FuelWidgetView(entry: $0)
        }
        .configurationDisplayName("Fuel Today")
        .description("Today's fuel spend, with a Stop Driving control during a drive.")
        .supportedFamilies([.systemSmall])
        .disfavoredOnCarPlayIfAvailable()
        .containerBackgroundRemovable(false)
    }
}

#Preview("Fuel Today", as: .systemSmall) {
    FuelTodayWidget()
} timeline: {
    FuelEntry.galleryExample
    FuelEntry(date: .now, snapshot: .empty, vehicle: nil, unavailable: true)
}
