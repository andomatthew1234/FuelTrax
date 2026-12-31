import SwiftUI
import MapKit
import PhotosUI
import VisionKit
import FuelCore
import FuelReports
import FuelIntegrations
import FuelTracking

struct FillUpForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: GarageStore

    @State var vehicleID: UUID?
    var scannerFirst = false
    var initialPumpCents: Double? = nil
    var initialStationName: String? = nil
    var existing: FillUp? = nil

    private enum EntryMode: String, CaseIterable {
        case totalPaid = "Total paid"
        case litresFilled = "L filled up"
    }

    private enum ActiveField {
        case amount
        case pumpPrice
    }

    @Namespace private var modePillNamespace

    @State private var initialized = false
    @State private var date = Date()
    @State private var entryMode: EntryMode = .totalPaid
    @State private var activeField: ActiveField = .amount
    @State private var amountText = ""
    @State private var pumpText = ""
    @State private var selectedStationName: String?
    @State private var showStationPicker = false
    @State private var showScanOptions = false
    @State private var camera = false
    @State private var showPhotoPicker = false
    @State private var photo: PhotosPickerItem?
    @State private var scanning = false
    @State private var scanStatus: String?
    @State private var scanID = UUID()

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    private var accentGreen: Color {
        colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)
    }

    private var activeVehicle: Vehicle? {
        vehicleID.flatMap { store.vehicle($0) }
    }

    private var parsedAmount: Double? {
        let v = ReportFormat.parse(amountText)
        return (v ?? 0) > 0 ? v : nil
    }

    private var parsedPumpCents: Double? {
        let v = ReportFormat.parse(pumpText)
        return (v ?? 0) > 0 ? v : nil
    }

    private var resolvedLitres: Double? {
        guard let amt = parsedAmount else { return nil }
        switch entryMode {
        case .litresFilled:
            return amt
        case .totalPaid:
            guard let cents = parsedPumpCents, cents > 0 else { return nil }
            return amt / (cents / 100.0)
        }
    }

    private var resolvedTotalAUD: Double? {
        guard let amt = parsedAmount else { return nil }
        switch entryMode {
        case .totalPaid:
            return amt
        case .litresFilled:
            guard let cents = parsedPumpCents, cents > 0 else { return nil }
            return amt * (cents / 100.0)
        }
    }

    private var valid: Bool {
        guard let vehicleID, store.vehicle(vehicleID)?.archived == false, !scanning else { return false }
        if existing != nil && existing?.litres == nil {
            return (resolvedLitres ?? 0) > 0 || (parsedPumpCents ?? 0) > 0
        }
        return (resolvedLitres ?? 0) > 0
    }

    var body: some View {
        let vehicles = store.vehicles.filter { !$0.archived }

        VStack(spacing: 0) {
            // Top Navigation Bar
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                        Text("Back")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(existing != nil ? "Edit Fill-Up" : "Log Fill-Up")
                    .font(.headline)

                Spacer()

                if !vehicles.isEmpty {
                    Menu {
                        ForEach(vehicles) { car in
                            Button {
                                vehicleID = car.id
                            } label: {
                                if vehicleID == car.id {
                                    Label(car.name, systemImage: "checkmark")
                                } else {
                                    Text(car.name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(activeVehicle?.name ?? "Car")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(cardBackground, in: Capsule())
                        .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 1))
                    }
                } else {
                    Color.clear.frame(width: 54, height: 1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 10)

            VStack(spacing: 12) {
                // 1. Big Bowser Readout Card
                amountReadoutCard

                // 2. Unified Pump Price Rectangle (Tap left to edit manually, tap 📍 Pick Map inside right)
                pumpPriceCard

                // 3. Prominent Scan Fuel Receipt Card
                scanReceiptCard

                if let scanStatus {
                    Text(scanStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }

                Spacer(minLength: 2)

                // 4. Built-in Oversized Numeric Keypad
                keypadGrid

                // 5. Full-Width Save Button
                Button {
                    save()
                } label: {
                    Text(existing != nil ? "Save Changes" : "Save Fill-Up")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.fuelYellow.opacity(valid ? 1.0 : 0.38), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!valid)
                .padding(.top, 2)
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .onAppear {
            setupInitialState()
        }
        .confirmationDialog("Scan Fuel Receipt", isPresented: $showScanOptions, titleVisibility: .visible) {
            if VNDocumentCameraViewController.isSupported {
                Button("Scan with Camera") { camera = true }
            }
            Button("Choose Receipt Photo") { showPhotoPicker = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photo, matching: .images)
        .sheet(isPresented: $camera) {
            ReceiptCamera { pages in
                camera = false
                if let pages {
                    if pages.isEmpty {
                        scanStatus = "Couldn’t read the camera image. Try again or enter manually."
                    } else {
                        Task { await recognise(pages) }
                    }
                }
            }
        }
        .sheet(isPresented: $showStationPicker) {
            FillUpStationMapPicker(
                fuelType: activeVehicle?.fuelType ?? "Petrol",
                onSelect: { name, cents in
                    selectedStationName = name
                    pumpText = String(format: "%.1f", cents)
                    activeField = .amount
                    showStationPicker = false
                }
            )
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadUnknown) }
                    await recognise([data])
                } catch {
                    scanStatus = "Couldn’t open that photo. Try another photo or enter manually."
                }
                photo = nil
            }
        }
    }

    // MARK: 1. Big Bowser Readout Card

    private var amountReadoutCard: some View {
        let isFocused = activeField == .amount
        return VStack(spacing: 10) {
            // Segmented toggle: Total paid | L filled up
            HStack(spacing: 2) {
                ForEach(EntryMode.allCases, id: \.self) { mode in
                    let isSelected = entryMode == mode
                    Button {
                        switchEntryMode(to: mode)
                    } label: {
                        Text(mode.rawValue)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(isSelected ? Color.fuelInk : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(Color.fuelYellow)
                                        .matchedGeometryEffect(id: "fillUpEntryMode", in: modePillNamespace)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Color.primary.opacity(0.07), in: Capsule())

            Text("Choose either **Total paid** or **L filled up**")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Text(formattedPrimaryDisplay)
                .font(.system(size: 42, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(amountText.isEmpty ? .tertiary : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.top, 2)

            Text(mirrorSubtitle)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(accentGreen)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(isFocused ? Color.fuelYellow : cardBorder, lineWidth: isFocused ? 1.6 : 1)
        )
        .shadow(color: isFocused ? Color.fuelYellow.opacity(0.14) : .clear, radius: 10, y: 0)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            withAnimation(.snappy(duration: 0.2)) {
                activeField = .amount
            }
        }
    }

    private var formattedPrimaryDisplay: String {
        let display = amountText.isEmpty ? "0" : amountText
        switch entryMode {
        case .totalPaid: return "A$\(display)"
        case .litresFilled: return "\(display) L"
        }
    }

    private var mirrorSubtitle: String {
        guard let cents = parsedPumpCents else {
            return "Tap Pump Price or Pick Map below"
        }
        let priceLabel = String(format: "%.1f c/L", cents)
        switch entryMode {
        case .totalPaid:
            if let litres = resolvedLitres {
                return String(format: "= %.1f L at %@", litres, priceLabel)
            }
            return "At \(priceLabel)"
        case .litresFilled:
            if let total = resolvedTotalAUD {
                return "= \(FuelFormat.money(total)) at \(priceLabel)"
            }
            return "At \(priceLabel)"
        }
    }

    // MARK: 2. Unified Pump Price Rectangle (Tap left to edit, tap 📍 Pick Map inside right)

    private var pumpPriceCard: some View {
        let isEditingPrice = activeField == .pumpPrice
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                if isEditingPrice {
                    Text("Editing Pump Price (c/L)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                } else if let station = selectedStationName {
                    Text("Pump Price · \(station)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accentGreen)
                        .lineLimit(1)
                } else {
                    Text("Pump Price · Tap to edit")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(pumpText.isEmpty ? "—" : pumpText)
                        .font(.fuelReading(.title3, weight: .bold))
                        .foregroundStyle(isEditingPrice ? (colorScheme == .dark ? Color.fuelYellow : Color.fuelAction) : .primary)
                    Text("c/L")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 6)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showStationPicker = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.caption.weight(.bold))
                    Text(selectedStationName ?? "Pick Map")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                }
                .foregroundStyle(accentGreen)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(accentGreen.opacity(colorScheme == .dark ? 0.16 : 0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(accentGreen.opacity(0.45), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pick fuel station on map")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isEditingPrice ? Color.fuelYellow : cardBorder, lineWidth: isEditingPrice ? 1.6 : 1)
        )
        .shadow(color: isEditingPrice ? Color.fuelYellow.opacity(0.14) : .clear, radius: 8, y: 0)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.snappy(duration: 0.2)) {
                activeField = (activeField == .pumpPrice) ? .amount : .pumpPrice
            }
        }
    }

    // MARK: 3. Prominent Scan Fuel Receipt Card

    private var scanReceiptCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if VNDocumentCameraViewController.isSupported {
                showScanOptions = true
            } else {
                showPhotoPicker = true
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.fuelYellow.opacity(colorScheme == .dark ? 0.18 : 0.22))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(Color.fuelYellow.opacity(0.45), lineWidth: 1)
                        )
                    if scanning {
                        ProgressView().controlSize(.small).tint(Color.fuelYellow)
                    } else {
                        Image(systemName: "doc.viewfinder")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelInk)
                    }
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(scanning ? "Reading Receipt…" : "Scan Fuel Receipt")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("Auto-fill total, litres & price")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 3) {
                    Text("Scan")
                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(scanning)
    }

    // MARK: 4. Built-in Oversized Numeric Keypad

    private var keypadGrid: some View {
        let rows: [[String]] = [
            ["1", "2", "3"],
            ["4", "5", "6"],
            ["7", "8", "9"],
            [".", "0", "⌫"]
        ]
        return VStack(spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            handleKeyPress(key)
                        } label: {
                            Group {
                                if key == "⌫" {
                                    Image(systemName: "delete.left.fill")
                                        .font(.title3.weight(.semibold))
                                } else {
                                    Text(key)
                                        .font(.title3.weight(.bold).monospacedDigit())
                                }
                            }
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Actions & Logic

    private func setupInitialState() {
        if !initialized {
            initialized = true
            if let existing {
                vehicleID = existing.vehicleID
                date = existing.date
                if let total = existing.receiptTotal, total > 0 {
                    entryMode = .totalPaid
                    amountText = String(format: "%.2f", total)
                } else if let litres = existing.litres, litres > 0 {
                    entryMode = .litresFilled
                    amountText = editable(litres)
                }
                if let cents = existing.centsPerLitre, cents > 0 {
                    pumpText = String(format: "%.1f", cents)
                }
            } else {
                if let initialPumpCents, initialPumpCents > 0 {
                    pumpText = String(format: "%.1f", initialPumpCents)
                }
                if let initialStationName, !initialStationName.isEmpty {
                    selectedStationName = initialStationName
                }
            }
        }

        if vehicleID == nil || store.vehicle(vehicleID)?.archived == true {
            vehicleID = store.vehicles.first { !$0.archived }?.id
        }

        // Fallback default pump price from vehicle's last known price if nothing was passed in.
        if existing == nil, pumpText.isEmpty, let vid = vehicleID,
           let lastCents = store.centsPerLitre(for: vid, at: date), lastCents > 0 {
            pumpText = String(format: "%.1f", lastCents)
        }

        if scannerFirst && existing == nil && amountText.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                if VNDocumentCameraViewController.isSupported {
                    camera = true
                } else {
                    showPhotoPicker = true
                }
            }
        }
    }

    private func switchEntryMode(to next: EntryMode) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if next != entryMode {
            if let amt = parsedAmount, let cents = parsedPumpCents, cents > 0 {
                if next == .litresFilled {
                    let litres = amt / (cents / 100.0)
                    amountText = String(format: "%.1f", litres)
                } else {
                    let total = amt * (cents / 100.0)
                    amountText = String(format: "%.2f", total)
                }
            }
            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                entryMode = next
            }
        }
        activeField = .amount
    }

    private func handleKeyPress(_ key: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var current = (activeField == .amount) ? amountText : pumpText

        if key == "⌫" {
            if !current.isEmpty { current.removeLast() }
        } else if key == "." {
            if !current.contains(".") {
                current = current.isEmpty ? "0." : (current + ".")
            }
        } else {
            if current == "0" {
                current = key
            } else {
                let maxDecimals = (activeField == .pumpPrice) ? 1 : 2
                if let dotIdx = current.firstIndex(of: ".") {
                    let decimals = current.distance(from: current.index(after: dotIdx), to: current.endIndex)
                    if decimals < maxDecimals && current.count < 8 {
                        current += key
                    }
                } else if current.count < 6 {
                    current += key
                }
            }
        }

        if activeField == .amount {
            amountText = current
        } else {
            pumpText = current
            selectedStationName = nil
        }
    }

    @MainActor private func recognise(_ pages: [Data]) async {
        let id = UUID()
        scanID = id
        scanning = true
        scanStatus = nil
        defer { if scanID == id { scanning = false } }
        do {
            let lines = try await ReceiptOCR.lines(in: pages)
            guard id == scanID else { return }
            let read = ReceiptReading(lines: lines)
            if let cents = read.centsPerLitre, cents > 0 {
                pumpText = String(format: "%.1f", cents)
            }
            if let total = read.total, total > 0 {
                entryMode = .totalPaid
                amountText = String(format: "%.2f", total)
            } else if let litres = read.litres, litres > 0 {
                entryMode = .litresFilled
                amountText = editable(litres)
            }
            scanStatus = lines.isEmpty
                ? "No receipt text found. Try a clearer photo or enter manually."
                : "Receipt scanned — check the figures and tap Save Fill-Up."
        } catch {
            scanStatus = "Couldn’t read the receipt. Try a clearer photo or enter manually."
        }
    }

    private func save() {
        guard valid, let vehicleID else { return }
        let fill = FillUp(
            id: existing?.id ?? UUID(),
            vehicleID: vehicleID,
            date: date,
            litres: resolvedLitres,
            centsPerLitre: parsedPumpCents,
            odometer: existing?.odometer,
            full: existing?.full ?? false,
            receiptTotal: resolvedTotalAUD
        )
        if store.save(fill) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}

// MARK: - Interactive Map Station Picker (Opened from 📍 Pick Map inside Pump Price)

private struct FillUpStationMapPicker: View {
    @Environment(\.dismiss) private var dismiss
    let fuelType: String
    let onSelect: (String, Double) -> Void

    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631),
            latitudinalMeters: 8_000,
            longitudinalMeters: 8_000
        )
    )
    @State private var stations: [StationPumpPrices.NearbyStation] = []
    @State private var isLoading = true

    private var gradeID: String {
        if fuelType.lowercased() == "diesel" { return StationPumpPrices.allDieselGradeID }
        return StationPumpPrices.preferredGradeID(for: fuelType)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $cameraPosition) {
                    UserAnnotation()
                    ForEach(stations) { station in
                        if let quote = station.quote(for: gradeID) {
                            let name = station.brand ?? station.name
                            Annotation(
                                name,
                                coordinate: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
                            ) {
                                Button {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    onSelect(name, quote.cents)
                                } label: {
                                    VStack(spacing: 1) {
                                        Text(String(format: "%.1f", quote.cents))
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(Color.fuelInk)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.fuelYellow, in: Capsule())
                                            .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                                            .shadow(color: .black.opacity(0.28), radius: 4, y: 1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
                .ignoresSafeArea(edges: .bottom)

                if isLoading {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Loading nearby stations…")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 20)
                } else {
                    Text("Tap a station price pin to apply it")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 20)
                }
            }
            .navigationTitle("Pick Fuel Station")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                await loadNearby()
            }
        }
    }

    @MainActor
    private func loadNearby() async {
        isLoading = true
        defer { isLoading = false }
        let fix = await FuelRuntime.shared.tracker.requestImmediateLocationIfMissing(timeout: 3.0)
        let center = fix?.coordinate ?? CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631)
        cameraPosition = .region(
            MKCoordinateRegion(center: center, latitudinalMeters: 7_500, longitudinalMeters: 7_500)
        )
        if let fetched = try? await StationPumpPrices.nearbyStations(
            latitude: center.latitude,
            longitude: center.longitude,
            radiusMeters: 9_000,
            maxResults: 60
        ) {
            stations = fetched.filter { $0.quote(for: gradeID) != nil }
        }
    }
}

private struct ReceiptCamera: UIViewControllerRepresentable {
    let finish: ([Data]?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let finish: ([Data]?) -> Void
        init(finish: @escaping ([Data]?) -> Void) { self.finish = finish }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            finish((0..<scan.pageCount).compactMap { scan.imageOfPage(at: $0).jpegData(compressionQuality: 0.88) })
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { finish(nil) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { finish([]) }
    }
}

enum BigFillUpInputMode: String, CaseIterable, Identifiable {
    case totalPrice
    case litres

    var id: Self { self }
    var title: String {
        switch self {
        case .totalPrice: "Total price ($)"
        case .litres: "Litres filled (L)"
        }
    }
}

struct ActiveFuelStopExperienceView: View {
    let stop: FuelStopSuggestion
    @ObservedObject var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var drive: ActiveRecording? {
        guard let active = tracking.active, active.id == stop.driveID else { return nil }
        return active
    }

    private var trip: Trip? { runtime.activeTrip() }
    private var resolvedVehicleID: UUID? {
        stop.vehicleID ?? drive?.vehicleID ?? runtime.todaySelectedVehicleID ?? runtime.real.activeVehicles.first?.id
    }
    private var vehicle: Vehicle? { runtime.real.vehicle(resolvedVehicleID) }
    private var vehicleName: String {
        vehicle?.name ?? drive?.context?.vehicleName ?? "Assign after drive"
    }
    private var resolvedCents: Double? {
        stop.suggestedCentsPerLitre
            ?? resolvedVehicleID.flatMap { runtime.real.centsPerLitre(for: $0, at: stop.date) }
    }
    private var resolvedFuelType: String {
        stop.fuelType ?? vehicle?.fuelType ?? drive?.context?.fuelType ?? "Fuel"
    }
    private var formattedSuggestedPrice: String? {
        guard let cents = resolvedCents, cents.isFinite, cents > 0 else { return nil }
        return FuelStopPrompt.formatCentsPerLitre(cents)
    }

    var body: some View {
        GeometryReader { proxy in
            let totalHeight = proxy.size.height
            let topHeight = min(220, max(136, totalHeight * 0.30))
            VStack(spacing: 0) {
                topThirdSummary
                    .frame(maxWidth: InstrumentLayout.readingWidth)
                    .frame(height: topHeight)
                    .padding(.horizontal, 20)

                Rectangle()
                    .fill(.white.opacity(0.14))
                    .frame(height: 1)

                bottomTwoThirds
                    .frame(maxWidth: InstrumentLayout.readingWidth, maxHeight: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.fuelInstrument.ignoresSafeArea())
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: stop.phase)
    }

    private var topThirdSummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                FuelMark(size: 24)
                Text("FuelTrax")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.fuelYellow)
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(Color.orange).frame(width: 7, height: 7)
                    Text("Recording")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.82))
                }
            }

            HStack(spacing: 12) {
                VehicleArtwork(vehicle: vehicle, size: 60, style: .thumbnail)
                VStack(alignment: .leading, spacing: 2) {
                    Text(vehicleName)
                        .font(.headline)
                        .lineLimit(1)
                    Text(resolvedFuelType)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(trip?.cost.map(FuelFormat.money) ?? "—")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.fuelYellow)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        if let km = trip?.km {
                            Text(FuelFormat.number(km, digits: 1) + " km")
                        } else {
                            Text("Distance pending")
                        }
                        if let started = drive?.startedAt {
                            Text("·")
                            Text(started, style: .timer)
                                .monospacedDigit()
                        }
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.72))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder
    private var bottomTwoThirds: some View {
        switch stop.phase {
        case .suggested:
            suggestedPane
        case .enteringOnPhone:
            BigFillUpEntryPanel(
                title: "Enter fill-up",
                station: stop.station,
                fuelType: resolvedFuelType,
                initialCentsPerLitre: resolvedCents,
                quotes: stop.quotes,
                vehicles: runtime.real.activeVehicles,
                initialVehicleID: resolvedVehicleID,
                showsEnterLater: true,
                onSelectQuote: { quote in runtime.selectFuelStopQuote(quote, for: stop.id) },
                onBack: { runtime.cancelEnteringFuelStopOnPhone(stop.id) },
                onDismiss: { runtime.dismissFuelStop(stop.id) },
                onEnterLater: { carID, cents in
                    runtime.approveFuelStopForLater(stop.id, vehicleID: carID, centsPerLitre: cents)
                },
                onSave: { carID, cents, litres, total in
                    runtime.completeFuelStop(stop, vehicleID: carID, cents: cents, litres: litres, total: total)
                }
            )
        case .approved:
            approvedPane
        }
    }

    private var suggestedPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Image(systemName: "fuelpump.fill")
                    .foregroundStyle(Color.fuelYellow)
                Text(stop.station)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: Capsule())

            VStack(alignment: .leading, spacing: 6) {
                Text("Approve fill-up?")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("We've detected a possible fuel fill-up here.")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.82))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(formattedSuggestedPrice.map { "Suggested price for \(resolvedFuelType): \($0)" }
                     ?? "Suggested price for \(resolvedFuelType): check pump price")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.fuelYellow)

                if stop.quotes.count > 1 {
                    Menu {
                        ForEach(stop.quotes) { quote in
                            Button("\(quote.grade) · \(FuelStopPrompt.formatCentsPerLitre(quote.cents))") {
                                runtime.selectFuelStopQuote(quote, for: stop.id)
                            }
                        }
                    } label: {
                        Label("Change fuel grade", systemImage: "chevron.up.chevron.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                }

                if !stop.quotes.isEmpty {
                    Link("© State of Victoria via Aus Fuel Watch",
                         destination: URL(string: "https://github.com/erad84/aus-fuel-watch#data-sources-and-attribution")!)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))

            Spacer(minLength: 8)

            VStack(spacing: 12) {
                Button {
                    runtime.beginEnteringFuelStopOnPhone(stop.id)
                } label: {
                    HStack(spacing: 10) {
                        Text("Enter total price or L filled-up")
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 6)
                        Image(systemName: "arrow.right")
                            .font(.headline.weight(.bold))
                    }
                    .font(.headline)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(.fuelApproveGreen)
                .foregroundStyle(.white)
                .accessibilityIdentifier("fuelStopEnterNow")

                HStack(spacing: 10) {
                    Button {
                        runtime.approveFuelStopForLater(stop.id, vehicleID: resolvedVehicleID, centsPerLitre: resolvedCents)
                    } label: {
                        Label("Approve and enter later", systemImage: "clock")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 16))
                    .tint(Color(white: 0.27))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("fuelStopEnterLater")

                    Button {
                        runtime.dismissFuelStop(stop.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.bold))
                            .frame(width: 52, height: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 16))
                    .tint(.fuelStop)
                    .foregroundStyle(.white)
                    .accessibilityLabel("Dismiss fill-up")
                    .accessibilityIdentifier("fuelStopDismiss")
                }
            }
        }
    }

    private var approvedPane: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 68, weight: .bold))
                .foregroundStyle(Color.fuelConfirmGreen)
            Text("All good!")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(Color.fuelConfirmGreen)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DeferredFillUpPromptSheet: View {
    let deferred: DeferredFillUp
    @ObservedObject var runtime: FuelRuntime

    private var initialVehicleID: UUID? {
        deferred.vehicleID ?? runtime.todaySelectedVehicleID ?? runtime.real.activeVehicles.first?.id
    }
    private var initialCents: Double? {
        deferred.suggestedCentsPerLitre
            ?? initialVehicleID.flatMap { runtime.real.centsPerLitre(for: $0, at: deferred.date) }
    }
    private var fuelLabel: String {
        deferred.fuelType
            ?? initialVehicleID.flatMap { runtime.real.vehicle($0)?.fuelType }
            ?? "Fuel"
    }

    var body: some View {
        VStack(spacing: 0) {
            BigFillUpEntryPanel(
                title: "Complete your fill-up",
                station: deferred.station,
                fuelType: fuelLabel,
                initialCentsPerLitre: initialCents,
                quotes: deferred.quotes,
                vehicles: runtime.real.activeVehicles,
                initialVehicleID: initialVehicleID,
                showsEnterLater: false,
                onSelectQuote: { quote in runtime.selectFuelStopQuote(quote, for: deferred.id) },
                onBack: nil,
                onDismiss: { runtime.dismissDeferredFillUp(deferred.id) },
                onEnterLater: nil,
                onSave: { carID, cents, litres, total in
                    runtime.saveDeferredFillUp(deferred, vehicleID: carID, cents: cents, litres: litres, total: total)
                }
            )
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.fuelInstrument.ignoresSafeArea())
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

struct BigFillUpEntryPanel: View {
    let title: String
    let station: String
    let fuelType: String
    let initialCentsPerLitre: Double?
    let quotes: [StationPumpPrices.Quote]
    let vehicles: [Vehicle]
    let initialVehicleID: UUID?
    let showsEnterLater: Bool
    let onSelectQuote: (StationPumpPrices.Quote) -> Void
    let onBack: (() -> Void)?
    let onDismiss: () -> Void
    let onEnterLater: ((UUID?, Double?) -> Void)?
    let onSave: (UUID?, Double, Double, Double) -> Bool

    @State private var mode: BigFillUpInputMode = .totalPrice
    @State private var primaryInput = ""
    @State private var pumpInput = ""
    @State private var editingPump = false
    @State private var selectedVehicleID: UUID?
    @State private var saveError = false
    @FocusState private var focusedField: FocusedField?

    private enum FocusedField: Hashable {
        case primary
        case pump
    }

    private var parsedCents: Double? {
        guard let value = ReportFormat.parse(pumpInput), value > 0 else { return nil }
        return value
    }

    private var parsedPrimary: Double? {
        guard let value = ReportFormat.parse(primaryInput), value > 0 else { return nil }
        return value
    }

    private var resolvedTotals: (cents: Double, litres: Double, total: Double)? {
        guard let cents = parsedCents, let amount = parsedPrimary else { return nil }
        switch mode {
        case .totalPrice:
            let litres = amount * 100 / cents
            guard litres.isFinite, litres > 0 else { return nil }
            return (cents, litres, amount)
        case .litres:
            let total = amount * cents / 100
            guard total.isFinite, total > 0 else { return nil }
            return (cents, amount, total)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    if let onBack {
                        Button(action: onBack) {
                            Label("Back", systemImage: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.title3.bold())
                        Text(station)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.circle)
                    .tint(.fuelStop)
                    .foregroundStyle(.white)
                    .accessibilityLabel("Dismiss fill-up")
                }

                HStack(spacing: 8) {
                    ForEach(BigFillUpInputMode.allCases) { option in
                        let selected = mode == option
                        Button {
                            mode = option
                            focusedField = .primary
                        } label: {
                            Text(option.title)
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(selected ? Color.fuelYellow : Color.white.opacity(0.09),
                                            in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(selected ? Color.fuelInk : .white)
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(mode == .totalPrice ? "TOTAL PAID" : "LITRES FILLED")
                        .font(.caption.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.65))

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if mode == .totalPrice {
                            Text("A$")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.fuelYellow)
                        }
                        TextField(mode == .totalPrice ? "80.00" : "42.5", text: $primaryInput)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .focused($focusedField, equals: .primary)
                            .accessibilityIdentifier("bigFillPrimaryInput")
                        if mode == .litres {
                            Text("L")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.fuelYellow)
                        }
                        if !primaryInput.isEmpty {
                            Button {
                                primaryInput = ""
                                focusedField = .primary
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear amount")
                        }
                    }

                    if let resolved = resolvedTotals {
                        let converted = mode == .totalPrice
                            ? "≈ \(ReportFormat.quantity(resolved.litres, unit: "L"))"
                            : "≈ \(ReportFormat.dollars(resolved.total))"
                        Text("\(converted) at \(FuelStopPrompt.formatCentsPerLitre(resolved.cents))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.fuelYellow)
                    } else if parsedCents == nil {
                        Text("Enter the pump price below to calculate your fill-up.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pump price · \(fuelType)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.68))
                            Text(parsedCents.map(FuelStopPrompt.formatCentsPerLitre) ?? "Price needed")
                                .font(.headline.monospacedDigit())
                        }
                        Spacer()
                        if quotes.count > 1 {
                            Menu {
                                ForEach(quotes) { quote in
                                    Button("\(quote.grade) · \(FuelStopPrompt.formatCentsPerLitre(quote.cents))") {
                                        pumpInput = editable(quote.cents)
                                        onSelectQuote(quote)
                                    }
                                }
                            } label: {
                                Text("Grade")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)
                        }
                        Button(editingPump || parsedCents == nil ? "Done" : "Edit") {
                            editingPump.toggle()
                            focusedField = editingPump ? .pump : .primary
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }

                    if editingPump || parsedCents == nil {
                        HStack(spacing: 8) {
                            TextField("195.9", text: $pumpInput)
                                .keyboardType(.decimalPad)
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .focused($focusedField, equals: .pump)
                                .accessibilityIdentifier("bigFillPumpPriceInput")
                            Text("c/L")
                                .font(.headline)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .padding(12)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(14)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))

                if vehicles.count > 1 {
                    HStack {
                        Text("Vehicle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Picker("Vehicle", selection: $selectedVehicleID) {
                            ForEach(vehicles) { car in
                                Text(car.name).tag(Optional(car.id))
                            }
                        }
                        .tint(.fuelYellow)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }

                Button {
                    guard let resolved = resolvedTotals else { return }
                    if !onSave(selectedVehicleID, resolved.cents, resolved.litres, resolved.total) {
                        saveError = true
                    }
                } label: {
                    Label("Save fill-up", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(.fuelApproveGreen)
                .foregroundStyle(.white)
                .disabled(resolvedTotals == nil || selectedVehicleID == nil)
                .accessibilityIdentifier("bigFillSave")

                if showsEnterLater, let onEnterLater {
                    Button {
                        onEnterLater(selectedVehicleID, parsedCents ?? initialCentsPerLitre)
                    } label: {
                        Label("Approve and enter later", systemImage: "clock")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 14))
                    .tint(Color(white: 0.27))
                    .foregroundStyle(.white)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            selectedVehicleID = initialVehicleID ?? vehicles.first?.id
            if pumpInput.isEmpty, let initialCentsPerLitre, initialCentsPerLitre > 0 {
                pumpInput = editable(initialCentsPerLitre)
            }
            if initialCentsPerLitre == nil {
                editingPump = true
                focusedField = .pump
            } else {
                focusedField = .primary
            }
        }
        .onChange(of: initialCentsPerLitre) { _, updated in
            if !editingPump, let updated, updated > 0 {
                pumpInput = editable(updated)
            }
        }
        .alert("Couldn’t save this fill-up", isPresented: $saveError) {
            Button("OK") {}
        }
    }
}
