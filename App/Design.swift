import SwiftUI
import FuelCore
import FuelIntegrations

enum InstrumentLayout {
    static let pageInset: CGFloat = 20
    static let panelInset: CGFloat = 18
    static let panelRadius: CGFloat = 22
    static let sectionGap: CGFloat = 16
    static let readingWidth: CGFloat = 660
}

extension Font {
    static func fuelReading(_ style: TextStyle, weight: Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight).monospacedDigit()
    }
}

extension Color {
    static let fuelYellow = Color(red: 1, green: 0.82, blue: 0.22)
    static let fuelInk = Color(red: 0.105, green: 0.12, blue: 0.115)
    static let fuelAction = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 1, green: 0.59, blue: 0.28, alpha: 1) : UIColor(red: 0.66, green: 0.245, blue: 0.035, alpha: 1) })
    static let fuelInstrument = Color(red: 0.072, green: 0.083, blue: 0.080)
    static let fuelStop = Color(red: 0.67, green: 0.14, blue: 0.13)
    static let fuelApproveGreen = Color(red: 0.13, green: 0.60, blue: 0.31)
    static let fuelConfirmGreen = Color(red: 0.24, green: 0.84, blue: 0.44)
}

extension View {
    func fuelPrimaryAction() -> some View {
        buttonStyle(.borderedProminent)
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle)
            .tint(.fuelYellow)
            .foregroundStyle(Color.fuelInk)
    }
}

struct FuelMark: View {
    var size: CGFloat = 42
    var body: some View { Image("FuelMark").resizable().frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.23)).accessibilityHidden(true) }
}

/// A native menu item uses a concrete image so UIKit can preserve its original paint.
struct VehiclePickerOption: View {
    let vehicle: Vehicle
    var showsArchived = false

    var body: some View {
        Label {
            Text(vehicle.name + (showsArchived && vehicle.archived ? " · archived" : ""))
        } icon: {
            if let pixels = SavedVehicleArtwork.thumbnail(for: vehicle.appearance)?.cgImage {
                // Native menu labels take the image's intrinsic size. Reuse the cached pixels.
                let scale = CGFloat(max(pixels.width, pixels.height)) / 28
                Image(uiImage: UIImage(cgImage: pixels, scale: scale, orientation: .up)).renderingMode(.original)
            } else {
                Image(systemName: "car.side")
            }
        }
    }
}

struct VehicleMenu: View {
    @EnvironmentObject var store: GarageStore
    @Binding var selection: UUID?
    var body: some View {
        Menu {
            Picker("Vehicle", selection: $selection) {
                Text("All Cars").tag(nil as UUID?)
                ForEach(store.vehicles) { vehicle in
                    VehiclePickerOption(vehicle: vehicle, showsArchived: true).tag(Optional(vehicle.id))
                }
            }
        } label: {
            HStack(spacing: 6) {
                if let vehicle = store.vehicle(selection) {
                    VehicleArtwork(vehicle: vehicle, size: 32, style: .thumbnail)
                } else {
                    Image(systemName: "car.2").accessibilityHidden(true)
                }
                Text(store.vehicle(selection)?.name ?? "All Cars")
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Color.fuelAction.opacity(0.11), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }.accessibilityLabel("Vehicle filter, " + (store.vehicle(selection)?.name ?? "All Cars")).accessibilityIdentifier("vehicleFilter")
    }
}

func numeric(_ text: String) -> Double? {
    guard let n = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), n.isFinite, n >= 0 else { return nil }
    return n
}
func editable(_ value: Double?) -> String {
    value.map { String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
}

struct UnitField: View {
    var label: String
    @Binding var text: String
    var unit: String
    var id: String = ""
    var placeholder = "Optional"
    var showsEditButton = false
    @FocusState private var editing: Bool
    private var identifier: String { id.isEmpty ? label : id }
    var body: some View {
        LabeledContent {
            HStack(spacing: 5) {
                TextField(LocalizedStringKey(placeholder), text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    .focused($editing).accessibilityLabel(label).accessibilityIdentifier(identifier)
                if !showsEditButton && editing && !text.isEmpty {
                    Button {
                        text = ""
                        editing = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.borderless)
                     .accessibilityLabel("Clear " + label)
                     .accessibilityIdentifier(identifier + ".clear")
                }
                Text(unit).foregroundStyle(.secondary).fixedSize()
                if showsEditButton {
                    let canClear = editing && !text.isEmpty
                    Button {
                        if canClear { text = "" }
                        editing = true
                    } label: {
                        Image(systemName: canClear ? "xmark.circle.fill" : "pencil")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.fuelAction)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel((canClear ? "Clear " : "Edit ") + label)
                    .accessibilityIdentifier(identifier + (canClear ? ".clear" : ".edit"))
                }
            }
        } label: { Text(label) }
    }
}
