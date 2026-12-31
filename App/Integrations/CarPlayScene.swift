import CarPlay
import Combine
import FuelIntegrations

/// Registered only by the entitlement-enabled scene manifest.
@MainActor
final class FuelCarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var subscription: AnyCancellable?
    private var information: CPInformationTemplate?

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        connect { interfaceController.setRootTemplate($0, animated: false, completion: nil) }
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        Task { await FuelRuntime.shared.carPlayDisconnected() }
        disconnect()
    }

    func connect(present: (CPInformationTemplate) -> Void) {
        // A CarPlay scene may be the first scene the system connects after relaunch.
        let runtime = FuelRuntime.shared
        if runtime.tracker.active == nil {
            _ = try? runtime.carPlayConnected()
            Task { await runtime.publish() }
        } else {
            Task {
                _ = try? await runtime.handleCarPlayConnected()
                await runtime.publish()
                _ = await DisplayBridge.shared.startActivityFromIntent()
            }
        }
        let initial = DisplayBridge.shared.snapshot
        let template = Self.template(for: initial)
        information = template
        present(template)
        var displayedDrive = initial.active?.id
        var displayedDemo = initial.isDemo
        subscription = DisplayBridge.shared.$snapshot.sink { [weak self] state in
            guard let self, let information else { return }
            let updated = Self.items(for: state)
            if !information.items.elementsEqual(updated, by: { $0.title == $1.title && $0.detail == $1.detail }) {
                information.items = updated
            }
            if displayedDrive != state.active?.id || displayedDemo != state.isDemo {
                displayedDrive = state.active?.id
                displayedDemo = state.isDemo
                information.actions = [Self.driveButton(for: state)]
            }
        }
    }

    func disconnect() {
        subscription = nil
        information = nil
    }

    static func template(for state: FuelDisplaySnapshot) -> CPInformationTemplate {
        CPInformationTemplate(title: "FuelTrax", layout: .leading, items: items(for: state), actions: [driveButton(for: state)])
    }

    private static func driveButton(for state: FuelDisplaySnapshot) -> CPTextButton {
        let shownID = state.active?.id
        let isDemo = state.isDemo
        let title = shownID == nil ? "Start Driving" : "Stop Driving"
        return CPTextButton(title: title, textStyle: .confirm) { _ in
            let runtime = FuelRuntime.shared
            guard runtime.demo == isDemo, runtime.tracker.active?.id == shownID else { return }
            if shownID == nil {
                runtime.startDriving()
            } else {
                runtime.tracker.end()
            }
            Task { await runtime.publish() }
        }
    }

    private static func items(for state: FuelDisplaySnapshot) -> [CPInformationItem] {
        let selectedVehicle = state.vehicles.first { $0.id == state.drivingVehicleID }?.name
        var items = [
            CPInformationItem(title: state.isDemo ? "Demo · status" : "Status", detail: state.active?.status ?? "Ready to drive"),
            CPInformationItem(title: state.active == nil ? "Vehicle" : "Recording vehicle",
                              detail: state.active?.vehicle ?? selectedVehicle ?? "Assign after the drive")
        ]
        if state.active == nil {
            items[0] = CPInformationItem(title: "Trip hasn't started. Start now?", detail: "Check your iPhone to start FuelTrax.")
        }
        if let active = state.active {
            items.append(CPInformationItem(title: "This drive", detail: active.distanceLabel))
        }
        items.append(CPInformationItem(title: "Last trip", detail: state.lastTrip ?? "No saved trips"))
        return items
    }
}
