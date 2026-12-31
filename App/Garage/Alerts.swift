import Foundation
import UserNotifications
import SwiftUI
import UIKit
import FuelCore
import FuelIntegrations

@MainActor
final class DriveAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = DriveAlerts()
    @Published var authorisation = UNAuthorizationStatus.notDetermined
    @Published var fuelStops = UserDefaults.standard.object(forKey: "fuelStopSuggestions") as? Bool ?? true
    @Published var tripAlerts = UserDefaults.standard.bool(forKey: "tripAlerts")
    @Published var digest = UserDefaults.standard.bool(forKey: "digest")
    @Published var minutes = UserDefaults.standard.object(forKey: "digestMinutes") as? Int ?? 18 * 60
    @Published var scope: UUID? = UserDefaults.standard.string(forKey: "digestScope").flatMap(UUID.init)
    private let centre = UNUserNotificationCenter.current()
    override init() { super.init(); centre.delegate = self }
    func refresh() async { authorisation = await centre.notificationSettings().authorizationStatus }
    func update(request: Bool = false) async {
        let prefs = UserDefaults.standard
        prefs.set(tripAlerts, forKey: "tripAlerts"); prefs.set(digest, forKey: "digest")
        prefs.set(minutes, forKey: "digestMinutes"); prefs.set(scope?.uuidString, forKey: "digestScope")
        if request && (tripAlerts || digest) { _ = try? await centre.requestAuthorization(options: [.alert, .sound]) }
        await refresh()
        if !tripAlerts {
            let ids = await centre.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("save-") }
            centre.removePendingNotificationRequests(withIdentifiers: ids)
        }
        rebuild(FuelRuntime.shared.real)
    }
    func rebuild(_ store: GarageStore) {
        guard !store.isDemo else { return }
        centre.removePendingNotificationRequests(withIdentifiers: ["evening"])
        guard digest, FuelRuntime.shared.realTracker.active == nil else { return }
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = minutes / 60; components.minute = minutes % 60
        guard let date = Calendar.current.date(from: components), date > Date() else { return }
        let rows = store.trips.filter { Calendar.current.isDateInToday($0.start) && (scope == nil || $0.vehicleID == scope) }
        guard !rows.isEmpty else { return }
        let priced = rows.compactMap(\.cost)
        let content = UNMutableNotificationContent(); content.title = "Your evening fuel summary"
        let amount = priced.isEmpty ? "Cost unavailable" : FuelFormat.money(priced.reduce(0,+))
        content.body = "\(rows.count) trip\(rows.count == 1 ? "" : "s") · \(amount)" + (priced.count < rows.count ? " · Incomplete cost" : "")
        content.userInfo = ["link": "fueltrax://today?day=\(Int(date.timeIntervalSince1970))" + (scope.map { "&vehicle=" + $0.uuidString } ?? "")]
        centre.add(UNNotificationRequest(identifier: "evening", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)), withCompletionHandler: nil)
    }
    func requestFuelStopPermission() async {
        guard fuelStops, await centre.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await centre.requestAuthorization(options: [.alert, .sound])
        await refresh()
    }
    func notifyFuelStop(_ stop: FuelStopSuggestion) {
        let content = UNMutableNotificationContent()
        content.title = "Approve fill-up?"
        if let cents = stop.suggestedCentsPerLitre, cents > 0 {
            let fuel = stop.fuelType ?? "Fuel"
            let formatted = FuelStopPrompt.formatCentsPerLitre(cents)
            content.body = "Suggested price for \(fuel): \(formatted) near \(stop.station)."
        } else {
            content.body = "We've detected a possible fuel fill-up near " + stop.station + "."
        }
        content.userInfo = ["link": "fueltrax://fill-stop/" + stop.id.uuidString]
        centre.add(UNNotificationRequest(identifier: "fuel-stop-" + stop.id.uuidString, content: content, trigger: nil), withCompletionHandler: nil)
    }
    func removeFuelStop(_ id: UUID) {
        let ids = ["fuel-stop-" + id.uuidString]
        centre.removePendingNotificationRequests(withIdentifiers: ids)
        centre.removeDeliveredNotifications(withIdentifiers: ids)
    }
    func notifyDeferredFillUp(_ deferred: DeferredFillUp) {
        let content = UNMutableNotificationContent()
        content.title = "Finish logging your fill-up"
        content.body = "Enter the total paid or litres filled at " + deferred.station + "."
        content.userInfo = ["link": "fueltrax://deferred-fill/" + deferred.id.uuidString]
        centre.add(UNNotificationRequest(identifier: "deferred-fill-" + deferred.id.uuidString, content: content, trigger: nil), withCompletionHandler: nil)
    }
    func removeDeferredFillUp(_ id: UUID) {
        let ids = ["deferred-fill-" + id.uuidString]
        centre.removePendingNotificationRequests(withIdentifiers: ids)
        centre.removeDeliveredNotifications(withIdentifiers: ids)
    }
    func saved(_ trip: Trip, in store: GarageStore) {
        guard !store.isDemo, tripAlerts, FuelRuntime.shared.realTracker.active == nil, scope == nil || scope == trip.vehicleID else { return }
        let content = UNMutableNotificationContent()
        content.title = "Trip saved · " + (store.vehicle(trip.vehicleID)?.name ?? "Needs Vehicle")
        content.body = (trip.cost.map(FuelFormat.money) ?? (trip.price == nil ? "Price needed" : "Fuel needed")) + " · Review your trip"
        content.userInfo = ["link":"fueltrax://trip/" + trip.id.uuidString]
        centre.add(UNNotificationRequest(identifier: "save-" + trip.id.uuidString, content: content, trigger: nil), withCompletionHandler: nil)
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let raw = response.notification.request.content.userInfo["link"] as? String, let url = URL(string: raw) {
            await MainActor.run { FuelRuntime.shared.open(url) }
        }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.identifier.hasPrefix("fuel-stop-")
            || notification.request.identifier.hasPrefix("deferred-fill-") { return [.banner] }
        return await MainActor.run { FuelRuntime.shared.realTracker.active == nil ? [.banner] : [] }
    }
}

struct AlertSettings: View {
    @ObservedObject var alerts = DriveAlerts.shared
    @EnvironmentObject var store: GarageStore
    @Environment(\.colorScheme) private var colorScheme

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if store.isDemo {
                    HStack(spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color.fuelYellow)
                        Text("Notification settings belong to your real garage.")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                }

                if alerts.authorisation == .denied {
                    Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
                        HStack(spacing: 12) {
                            Image(systemName: "bell.slash.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(Color.red, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Notifications are off")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("Tap to allow notifications in iPhone Settings")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.forward")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.fuelAction)
                        }
                        .padding(14)
                        .background(Color.red.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.red.opacity(0.45), lineWidth: 1))
                    }
                }

                // Toggles Card
                VStack(spacing: 0) {
                    alertToggleRow(
                        icon: "fuelpump.fill",
                        color: .green,
                        title: "Fuel station suggestions",
                        subtitle: "Detect fill-ups when CarPlay reconnects near a servo",
                        isOn: $alerts.fuelStops
                    )
                    Divider().padding(.leading, 56)
                    alertToggleRow(
                        icon: "checkmark.circle.fill",
                        color: .blue,
                        title: "Trip saved",
                        subtitle: "Summary banner after each drive finishes",
                        isOn: $alerts.tripAlerts
                    )
                    Divider().padding(.leading, 56)
                    alertToggleRow(
                        icon: "moon.stars.fill",
                        color: .orange,
                        title: "Evening summary",
                        subtitle: "Daily fuel spend recap on days you drove",
                        isOn: $alerts.digest
                    )
                }
                .padding(.vertical, 4)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                // Schedule & Vehicle Scope Card
                VStack(spacing: 0) {
                    if alerts.digest {
                        HStack {
                            Text("Summary time")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            DatePicker("Summary time", selection: Binding(get: {
                                Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(alerts.minutes * 60))
                            }, set: { date in
                                alerts.minutes = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
                            }), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        Divider().padding(.leading, 16)
                    }

                    HStack {
                        Text("Vehicles")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("Vehicles", selection: $alerts.scope) {
                            Text("All Cars").tag(nil as UUID?)
                            ForEach(store.activeVehicles) { Text($0.name).tag(Optional($0.id)) }
                        }
                        .tint(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .disabled(store.isDemo)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await alerts.refresh() }
        .onChange(of: alerts.fuelStops) { _, enabled in
            UserDefaults.standard.set(enabled, forKey: "fuelStopSuggestions")
            if enabled { Task { await alerts.requestFuelStopPermission() } }
            else { FuelRuntime.shared.disableFuelStops() }
        }
        .onChange(of: alerts.tripAlerts) { _, enabled in Task { await alerts.update(request: enabled) } }
        .onChange(of: alerts.digest) { _, enabled in Task { await alerts.update(request: enabled) } }
        .onChange(of: alerts.minutes) { Task { await alerts.update() } }
        .onChange(of: alerts.scope) { Task { await alerts.update() } }
    }

    private func alertToggleRow(icon: String, color: Color, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(Color.fuelYellow)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
