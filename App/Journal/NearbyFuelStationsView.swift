import SwiftUI
import MapKit
import Charts
import CoreLocation
import FuelCore
import FuelIntegrations

private enum StationSheetDetent: Int {
    case compact = 0
    case medium = 1
    case expanded = 2
}

struct NearbyFuelStationsView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    var isRootTab = false

    private enum DisplayMode: String, CaseIterable {
        case map = "Map"
        case list = "List"
    }

    private enum ListSort: String, CaseIterable {
        case bestValue = "Best Value"
        case cheapest = "Cheapest"
        case nearest = "Nearest"
    }

    private struct BestValueResult: Equatable {
        let station: StationPumpPrices.NearbyStation
        let pumpCents: Double
        let roadKm: Double
        let driveCostAUD: Double
        let totalCostAUD: Double
    }

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var gradePillNamespace

    @State private var displayMode: DisplayMode = .map
    @State private var listSort: ListSort = .bestValue
    @State private var selectedVehicleID: UUID?
    @State private var selectedGrade: String = "U91"
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var lastSearchedCenter: CLLocationCoordinate2D?
    @State private var lastSearchedRadius: Double = 10_500
    @State private var showSearchThisArea = false
    @State private var drawerDragOffset: CGFloat = 0
    @State private var listDragOffset: CGFloat = 0
    @State private var userCoordinate: CLLocationCoordinate2D?
    @State private var bestValueTask: Task<Void, Never>?
    @State private var stations: [StationPumpPrices.NearbyStation] = []
    @State private var selectedStation: StationPumpPrices.NearbyStation?
    @State private var sheetDetent: StationSheetDetent = .medium
    @State private var bestValueResult: BestValueResult?
    @State private var isCalculatingBestValue = false
    @State private var isLoading = false
    @State private var statusBanner: String?
    @State private var outsideVictoria = false
    @State private var fillUpPriceToLog: Double?
    @State private var fillUpStationNameToLog: String?
    @State private var showFillUpSheet = false
    @State private var navigatingStation: StationPumpPrices.NearbyStation?
    @State private var pendingNavigationStation: StationPumpPrices.NearbyStation?
    @State private var quickDirectionsStation: StationPumpPrices.NearbyStation?
    @State private var navigationVehicle: Vehicle?
    @State private var hasLoadedOnce = false

    private static let melbourneCenter = CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631)
    private static let assumedFillLitres: Double = 50.0

    private var activeVehicle: Vehicle? {
        if let selectedVehicleID, let match = store.vehicle(selectedVehicleID) { return match }
        return store.vehicle(runtime.todaySelectedVehicleID) ?? store.activeVehicles.first
    }

    /// Fuel grades strictly filtered to match the selected vehicle's fuel type.
    private var availableGrades: [String] {
        guard let fuel = activeVehicle?.fuelType.lowercased() else {
            return StationPumpPrices.gradeOrder
        }
        switch fuel {
        case "diesel":
            return [StationPumpPrices.allDieselGradeID, "DSL", "PDSL"]
        case "petrol", "petrol hybrid", "e10":
            return ["U91", "P95", "P98", "E10"]
        case "lpg":
            return ["LPG"]
        default:
            return StationPumpPrices.gradeOrder
        }
    }

    /// Always show all stations in the area (unpriced stations display "-").
    private var displayedStations: [StationPumpPrices.NearbyStation] {
        stations
    }

    /// Stations currently inside the visible map rectangle so the cheapest & best-value highlights always match what's on screen.
    private var visibleViewportStations: [StationPumpPrices.NearbyStation] {
        guard let region = visibleRegion else { return displayedStations }
        let minLat = region.center.latitude - region.span.latitudeDelta * 0.5
        let maxLat = region.center.latitude + region.span.latitudeDelta * 0.5
        let minLon = region.center.longitude - region.span.longitudeDelta * 0.5
        let maxLon = region.center.longitude + region.span.longitudeDelta * 0.5
        let inView = displayedStations.filter {
            (minLat...maxLat).contains($0.latitude) && (minLon...maxLon).contains($0.longitude)
        }
        return inView.isEmpty ? displayedStations : inView
    }

    private var cheapestStationInView: StationPumpPrices.NearbyStation? {
        visibleViewportStations
            .filter { $0.quote(for: selectedGrade) != nil }
            .min { ($0.quote(for: selectedGrade)?.cents ?? .infinity) < ($1.quote(for: selectedGrade)?.cents ?? .infinity) }
    }

    /// Map rendering order: unpriced first, regular priced next, cheapest (yellow), best value (green), selected on very top.
    private var mapOrderedStations: [StationPumpPrices.NearbyStation] {
        let cheapestID = cheapestStationInView?.id
        let bestID = bestValueResult?.station.id
        return displayedStations.sorted { lhs, rhs in
            pinRank(lhs, cheapestID: cheapestID, bestID: bestID) < pinRank(rhs, cheapestID: cheapestID, bestID: bestID)
        }
    }

    private func pinRank(_ station: StationPumpPrices.NearbyStation, cheapestID: String?, bestID: String?) -> Int {
        if selectedStation?.id == station.id { return 4 }
        if station.id == bestID { return 3 }
        if station.id == cheapestID { return 2 }
        if station.quote(for: selectedGrade) != nil { return 1 }
        return 0
    }

    private var sortedStations: [StationPumpPrices.NearbyStation] {
        switch listSort {
        case .nearest:
            return displayedStations.sorted { $0.distanceMeters < $1.distanceMeters }
        case .cheapest:
            return displayedStations.sorted { lhs, rhs in
                let lp = lhs.quote(for: selectedGrade)?.cents
                let rp = rhs.quote(for: selectedGrade)?.cents
                switch (lp, rp) {
                case let (l?, r?) where l != r: return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return lhs.distanceMeters < rhs.distanceMeters
                }
            }
        case .bestValue:
            let bestID = bestValueResult?.station.id
            return displayedStations.sorted { lhs, rhs in
                if lhs.id == bestID { return true }
                if rhs.id == bestID { return false }
                let lCost = quickEstimatedTotalCost(for: lhs) ?? .infinity
                let rCost = quickEstimatedTotalCost(for: rhs) ?? .infinity
                return lCost < rCost
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            mapContent

            if displayMode == .list {
                Color.black.opacity(0.32)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                            displayMode = .map
                        }
                    }
                    .transition(.opacity)

                listContent
                    .transition(.move(edge: .bottom))
                    .zIndex(5)
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.84), value: displayMode)
        .navigationTitle("Fuel Map")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(isRootTab ? .visible : .hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !store.activeVehicles.isEmpty {
                    Menu {
                        ForEach(store.activeVehicles) { vehicle in
                            Button {
                                selectVehicle(vehicle)
                            } label: {
                                if activeVehicle?.id == vehicle.id {
                                    Label(vehicle.name, systemImage: "checkmark")
                                } else {
                                    Text(vehicle.name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(activeVehicle?.name ?? "Car")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                    }
                    .accessibilityLabel("Choose vehicle for fuel map")
                }

                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        displayMode = displayMode == .map ? .list : .map
                    }
                } label: {
                    Image(systemName: displayMode == .map ? "list.bullet" : "map")
                        .font(.body.weight(.semibold))
                }
                .accessibilityLabel(displayMode == .map ? "Switch to list view" : "Switch to map view")
            }
        }
        .fullScreenCover(isPresented: $showFillUpSheet) {
            FillUpForm(
                vehicleID: activeVehicle?.id,
                initialPumpCents: fillUpPriceToLog,
                initialStationName: fillUpStationNameToLog
            )
        }
        .sheet(item: $pendingNavigationStation) { station in
            NavigationStack {
                List {
                    Section {
                        ForEach(store.activeVehicles) { car in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                navigationVehicle = car
                                selectVehicle(car)
                                runtime.selectTodayVehicle(car.id)
                                pendingNavigationStation = nil
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                    navigatingStation = station
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    VehicleArtwork(vehicle: car, size: 46, style: .thumbnail)
                                        .frame(width: 56, height: 38)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(car.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Text(car.fuelType)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if activeVehicle?.id == car.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color.fuelYellow)
                                    } else {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("Which car would you like to start the destination in?")
                            .textCase(nil)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.bottom, 4)
                    }
                }
                .navigationTitle(station.brand ?? station.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { pendingNavigationStation = nil }
                    }
                }
            }
            .presentationDetents([.medium])
        }
        .fullScreenCover(item: $navigatingStation) { station in
            FuelStationNavigationView(
                tracking: tracking,
                station: station,
                vehicle: navigationVehicle ?? activeVehicle,
                selectedGrade: selectedGrade,
                onLogFillUp: { cents in
                    fillUpPriceToLog = cents
                    fillUpStationNameToLog = station.brand ?? station.name
                    showFillUpSheet = true
                }
            )
        }
        .onChange(of: selectedGrade) { _, _ in
            scheduleBestValueCalculation()
        }
        .task {
            guard !hasLoadedOnce else { return }
            hasLoadedOnce = true
            if let initial = activeVehicle {
                selectedVehicleID = initial.id
                syncGradeForVehicle(initial)
            }
            await loadNearCurrentLocation()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-FuelTraxNavDemo") {
                if let demoStation = stations.first(where: { $0.distanceMeters < 5_000 }) ?? stations.first {
                    navigationVehicle = activeVehicle
                    navigatingStation = demoStation
                }
            }
            #endif
        }
    }

    private func selectVehicle(_ vehicle: Vehicle) {
        selectedVehicleID = vehicle.id
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            syncGradeForVehicle(vehicle)
        }
        scheduleBestValueCalculation()
    }

    private func syncGradeForVehicle(_ vehicle: Vehicle) {
        let allowed = availableGrades
        let preferred = StationPumpPrices.preferredGradeID(for: vehicle.fuelType)
        if !allowed.contains(selectedGrade) {
            selectedGrade = allowed.contains(preferred) ? preferred : (allowed.first ?? "U91")
        }
    }

    private var mapContent: some View {
        ZStack(alignment: .top) {
            Map(position: $cameraPosition) {
                UserAnnotation()
                ForEach(mapOrderedStations) { station in
                    let coord = CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
                    let quote = station.quote(for: selectedGrade)
                    let isSelected = selectedStation?.id == station.id
                    let isBestValue = bestValueResult?.station.id == station.id
                    let isCheapest = cheapestStationInView?.id == station.id

                    Annotation("", coordinate: coord, anchor: .bottom) {
                        Button {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                                selectedStation = station
                                sheetDetent = .medium
                            }
                        } label: {
                            StationPricePin(
                                cents: quote?.cents,
                                isPremiumFallback: selectedGrade == StationPumpPrices.allDieselGradeID && quote?.id == "PDSL",
                                isSelected: isSelected,
                                isBestValue: isBestValue,
                                isCheapest: isCheapest
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(station.name), \(quote.map { String(format: "%.1f cents per litre", $0.cents) } ?? "price unavailable")")
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .onMapCameraChange(frequency: .onEnd) { context in
                let region = context.region
                visibleRegion = region
                let center = region.center
                let visibleSpanMeters = max(region.span.latitudeDelta, region.span.longitudeDelta) * 111_000
                let visibleRadiusMeters = visibleSpanMeters * 0.55

                let movedMeters: Double
                if let last = lastSearchedCenter {
                    movedMeters = CLLocation(latitude: center.latitude, longitude: center.longitude)
                        .distance(from: CLLocation(latitude: last.latitude, longitude: last.longitude))
                } else {
                    movedMeters = 0
                }

                let minLat = region.center.latitude - region.span.latitudeDelta * 0.5
                let maxLat = region.center.latitude + region.span.latitudeDelta * 0.5
                let minLon = region.center.longitude - region.span.longitudeDelta * 0.5
                let maxLon = region.center.longitude + region.span.longitudeDelta * 0.5
                let anyStationVisible = stations.contains {
                    (minLat...maxLat).contains($0.latitude) && (minLon...maxLon).contains($0.longitude)
                }

                let shouldOfferSearch = !isLoading && lastSearchedCenter != nil && (
                    movedMeters > max(1_000, lastSearchedRadius * 0.35)
                    || visibleRadiusMeters > lastSearchedRadius * 1.40
                    || (!stations.isEmpty && !anyStationVisible)
                )

                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    showSearchThisArea = shouldOfferSearch
                }
                if !shouldOfferSearch {
                    scheduleBestValueCalculation()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            // FM2 Minimal Floating Top Bar (Vehicle Pill on left, Current Location on right) + "Search this area" pill
            if !(selectedStation != nil && sheetDetent == .expanded) {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        if !store.activeVehicles.isEmpty {
                            Menu {
                                ForEach(store.activeVehicles) { vehicle in
                                    Button {
                                        selectVehicle(vehicle)
                                    } label: {
                                        if activeVehicle?.id == vehicle.id {
                                            Label(vehicle.name, systemImage: "checkmark")
                                        } else {
                                            Text(vehicle.name)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if let car = activeVehicle {
                                        VehicleArtwork(vehicle: car, size: 22, style: .thumbnail)
                                            .frame(width: 28, height: 18)
                                            .accessibilityHidden(true)
                                    } else {
                                        Image(systemName: "car.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                    }
                                    Text(activeVehicle?.name ?? "Vehicle")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.regularMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(.primary.opacity(0.12), lineWidth: 1))
                                .shadow(color: .black.opacity(0.16), radius: 8, y: 2)
                            }
                            .accessibilityLabel("Choose vehicle for fuel map")
                        }

                        Spacer(minLength: 8)

                        if isLoading && !displayedStations.isEmpty {
                            ProgressView()
                                .controlSize(.small)
                                .frame(width: 38, height: 38)
                                .background(.regularMaterial, in: Circle())
                                .overlay(Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 1))
                                .transition(.scale.combined(with: .opacity))
                        }

                        // Current GPS Location button — zooms straight in to street level
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task { await loadNearCurrentLocation(streetZoom: true) }
                        } label: {
                            Image(systemName: "location.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 38, height: 38)
                                .background(.regularMaterial, in: Circle())
                                .overlay(Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 1))
                                .shadow(color: .black.opacity(0.16), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Current location")
                    }
                    .padding(.horizontal, 14)

                    if showSearchThisArea {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            searchVisibleArea()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption.weight(.bold))
                                Text("Search this area")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(Color.fuelInk)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Color.fuelYellow, in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                            .shadow(color: .black.opacity(0.24), radius: 10, y: 3)
                        }
                        .buttonStyle(.plain)
                        .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.92)))
                        .accessibilityIdentifier("searchThisAreaButton")
                    }

                    if let statusBanner {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(Color.fuelYellow)
                            Text(statusBanner)
                                .font(.caption.weight(.medium))
                                .lineLimit(2)
                            if outsideVictoria {
                                Spacer(minLength: 4)
                                Button("Melbourne") {
                                    Task { await loadStations(near: Self.melbourneCenter, radiusMeters: 10_500, updateCamera: true) }
                                }
                                .font(.caption.weight(.bold))
                                .buttonStyle(.borderedProminent)
                                .tint(Color.fuelYellow)
                                .foregroundStyle(Color.fuelInk)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.10), lineWidth: 0.8))
                        .padding(.horizontal, 14)
                    }
                }
                .padding(.top, 8)
            }

            // Subtle dim scrim behind Expanded station sheet (tap to collapse back to Medium)
            if selectedStation != nil && sheetDetent == .expanded {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.interactiveSpring(response: 0.36, dampingFraction: 0.84)) {
                            sheetDetent = .medium
                        }
                    }
                    .transition(.opacity)
            }

            // FM2 Bottom Area: Station Detail Sheet OR Bottom Cockpit Drawer
            VStack(spacing: 10) {
                Spacer()
                if let station = selectedStation {
                    StationDetailSheet(
                        station: station,
                        selectedGrade: selectedGrade,
                        detent: $sheetDetent,
                        isBestValue: bestValueResult?.station.id == station.id,
                        isCheapest: cheapestStationInView?.id == station.id,
                        bestValueDriveCost: bestValueResult?.station.id == station.id ? bestValueResult?.driveCostAUD : nil,
                        onClose: {
                            withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.86)) {
                                selectedStation = nil
                                sheetDetent = .medium
                            }
                        },
                        onLogFillUp: { cents in
                            fillUpPriceToLog = cents
                            fillUpStationNameToLog = station.brand ?? station.name
                            showFillUpSheet = true
                        },
                        onStartFuelTraxNav: {
                            if store.activeVehicles.isEmpty {
                                navigationVehicle = nil
                                navigatingStation = station
                            } else {
                                pendingNavigationStation = station
                            }
                        }
                    )
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .bottom).combined(with: .opacity)
                    ))
                    .padding(.horizontal, sheetDetent == .expanded ? 4 : 12)
                    .padding(.bottom, sheetDetent == .expanded ? 4 : 12)
                } else {
                    fm2BottomCockpitDrawer
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.interactiveSpring(response: 0.38, dampingFraction: 0.84), value: displayedStations.isEmpty)
            .animation(.interactiveSpring(response: 0.38, dampingFraction: 0.84), value: isLoading)
            .animation(.interactiveSpring(response: 0.36, dampingFraction: 0.84), value: selectedStation?.id)
            .animation(.interactiveSpring(response: 0.36, dampingFraction: 0.84), value: sheetDetent)
        }
    }

    private func searchVisibleArea() {
        guard let region = visibleRegion else { return }
        withAnimation(.snappy(duration: 0.2)) {
            showSearchThisArea = false
        }
        let spanMeters = max(region.span.latitudeDelta, region.span.longitudeDelta) * 111_000
        let radius = min(45_000, max(2_500, spanMeters * 0.65))
        Task {
            await loadStations(near: region.center, radiusMeters: radius, updateCamera: false)
        }
    }

    private var fm2BottomCockpitDrawer: some View {
        let drawerBg: Color = colorScheme == .dark
            ? Color(red: 0.09, green: 0.10, blue: 0.096).opacity(0.96)
            : Color(.systemBackground).opacity(0.96)
        let drawerBorder: Color = colorScheme == .dark
            ? Color.white.opacity(0.13)
            : Color.primary.opacity(0.10)

        return VStack(spacing: 11) {
            Capsule()
                .fill(Color.primary.opacity(0.22))
                .frame(width: 36, height: 4)
                .padding(.top, 2)

            // Row 1: Morphing fuel grade pills + List button
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(availableGrades, id: \.self) { grade in
                            let active = selectedGrade == grade
                            Button {
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.76)) {
                                    selectedGrade = grade
                                }
                            } label: {
                                Text(StationPumpPrices.shortGradeLabel(for: grade))
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(active ? Color.fuelInk : .primary)
                                    .background {
                                        if active {
                                            Capsule()
                                                .fill(Color.fuelYellow)
                                                .matchedGeometryEffect(id: "activeGradePill", in: gradePillNamespace)
                                        } else {
                                            Capsule()
                                                .fill(Color.primary.opacity(0.08))
                                        }
                                    }
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    withAnimation(.snappy(duration: 0.24)) {
                        displayMode = .list
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("List")
                        Image(systemName: "arrow.up")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open list of fuel stations")
            }

            // Row 2: Loading bar OR Side-by-Side Best Value (Green) & Cheapest (Yellow) Cards
            if displayedStations.isEmpty && isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color.fuelYellow)
                    Text("Loading nearby fuel stations...")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else if !outsideVictoria, !displayedStations.isEmpty {
                HStack(spacing: 10) {
                    fm2BestValueCard
                    fm2CheapestCard
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .background(drawerBg, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(drawerBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.24), radius: 14, y: -2)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .offset(y: max(-44, min(14, drawerDragOffset)))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    let dx = abs(value.translation.width)
                    let dy = value.translation.height
                    guard abs(dy) > dx * 1.2 else { return }
                    drawerDragOffset = dy < 0 ? dy * 0.45 : dy * 0.12
                }
                .onEnded { value in
                    let dx = abs(value.translation.width)
                    let dy = value.translation.height
                    let predicted = value.predictedEndTranslation.height
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                        drawerDragOffset = 0
                    }
                    if abs(dy) > dx * 1.15 && (dy < -28 || predicted < -65) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.25)) {
                            displayMode = .list
                        }
                    }
                }
        )
    }

    @ViewBuilder
    private var fm2BestValueCard: some View {
        let green = Color.fuelApproveGreen
        if isCalculatingBestValue && bestValueResult == nil {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini).tint(green)
                    Text("Best Value")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(green)
                }
                Text("Calculating...")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(green.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(green.opacity(0.45), lineWidth: 1))
        } else if let best = bestValueResult {
            Button { focusOnStation(best.station) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text("Best Value")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(green)
                        Spacer(minLength: 2)
                        if isCalculatingBestValue {
                            ProgressView().controlSize(.mini).tint(green)
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(String(format: "%.1f", best.pumpCents))
                            .font(.fuelReading(.headline, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("c/L")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text("\(best.station.brand ?? best.station.name) · \(String(format: "%.1f km", best.roadKm))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("~\(FuelFormat.money(best.driveCostAUD)) to drive there")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(green)
                        .lineLimit(1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
                .background(green.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(green.opacity(0.48), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var fm2CheapestCard: some View {
        if let cheapest = cheapestStationInView,
           let quote = cheapest.quote(for: selectedGrade) {
            Button { focusOnStation(cheapest) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cheapest \(StationPumpPrices.shortGradeLabel(for: selectedGrade))")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(String(format: "%.1f", quote.cents))
                            .font(.fuelReading(.headline, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("c/L")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text("\(cheapest.brand ?? cheapest.name) · \(formatDistance(cheapest.distanceMeters))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
                .background(Color.fuelYellow.opacity(colorScheme == .dark ? 0.14 : 0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.50), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func focusOnStation(_ station: StationPumpPrices.NearbyStation) {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude),
            latitudinalMeters: 3_500,
            longitudinalMeters: 3_500
        )
        withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
            selectedStation = station
            sheetDetent = .medium
            displayMode = .map
            cameraPosition = .region(region)
            visibleRegion = region
        }
    }

    private func estimatedDriveCostAUD(for station: StationPumpPrices.NearbyStation) -> Double? {
        guard let quote = station.quote(for: selectedGrade) else { return nil }
        if bestValueResult?.station.id == station.id, let best = bestValueResult {
            return best.driveCostAUD
        }
        let lPer100 = activeVehicle?.average ?? 8.5
        let roadKm = (station.distanceMeters / 1_000.0) * 1.25
        let litres = (roadKm / 100.0) * lPer100
        return litres * (quote.cents / 100.0)
    }

    private var listContent: some View {
        VStack(spacing: 0) {
            // Swipe-down grabber + header bar to glide back to Map effortlessly
            VStack(spacing: 10) {
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 44, height: 5)
                    .padding(.top, 10)

                HStack {
                    Text("Nearby Stations")
                        .font(.headline)
                    Spacer()
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                            displayMode = .map
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Map")
                            Image(systemName: "arrow.down")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                // Unified Filter & Sort Controls (same pill style for Grade + Sort)
                VStack(spacing: 7) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(availableGrades, id: \.self) { grade in
                                let active = selectedGrade == grade
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                                        selectedGrade = grade
                                    }
                                } label: {
                                    Text(StationPumpPrices.shortGradeLabel(for: grade))
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .frame(minWidth: 68)
                                        .foregroundStyle(active ? Color.fuelInk : .primary)
                                        .background(active ? Color.fuelYellow : Color.clear, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                    }

                    HStack(spacing: 4) {
                        ForEach(ListSort.allCases, id: \.self) { sort in
                            let active = listSort == sort
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                                    listSort = sort
                                }
                            } label: {
                                Text(sort.rawValue)
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .foregroundStyle(active ? Color.fuelInk : .primary)
                                    .background(active ? Color.fuelYellow : Color.clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 10)
            .background(Color(.systemGroupedBackground))
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        let dx = abs(value.translation.width)
                        let dy = value.translation.height
                        guard dy > 0, dy > dx * 1.15 else { return }
                        listDragOffset = dy
                    }
                    .onEnded { value in
                        let dy = value.translation.height
                        let predicted = value.predictedEndTranslation.height
                        if dy > 70 || predicted > 140 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                                listDragOffset = 0
                                displayMode = .map
                            }
                        } else {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                listDragOffset = 0
                            }
                        }
                    }
            )

            if displayedStations.isEmpty && !isLoading {
                ContentUnavailableView(
                    "No Fuel Stations Found",
                    systemImage: "fuelpump.slash",
                    description: Text(statusBanner ?? "Move the map or enable location access to see nearby stations.")
                )
            } else {
                List(sortedStations) { station in
                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            focusOnStation(station)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(station.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if bestValueResult?.station.id == station.id {
                                        Text("Best Value")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.fuelApproveGreen, in: Capsule())
                                            .foregroundStyle(.white)
                                    } else if cheapestStationInView?.id == station.id {
                                        Text("Cheapest")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.fuelYellow, in: Capsule())
                                            .foregroundStyle(Color.fuelInk)
                                    }
                                }
                                HStack(spacing: 5) {
                                    if let brand = station.brand, !brand.isEmpty {
                                        Text(brand)
                                        Text("·")
                                    }
                                    Text(formatDistance(station.distanceMeters))
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                                if listSort == .bestValue, let driveCost = estimatedDriveCostAUD(for: station) {
                                    Text("~\(FuelFormat.money(driveCost)) to drive there")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(Color.fuelApproveGreen)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if let quote = station.quote(for: selectedGrade) {
                            let isBest = bestValueResult?.station.id == station.id
                            let isCheapest = cheapestStationInView?.id == station.id
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f", quote.cents))
                                    .font(.title3.weight(.bold).monospacedDigit())
                                    .foregroundStyle(isBest ? Color.fuelApproveGreen : (isCheapest ? Color.fuelAction : .primary))
                                Text("c/L")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("-")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }

                        // Quick Directions button
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            quickDirectionsStation = station
                        } label: {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(width: 36, height: 36)
                                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Directions to \(station.name)")
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.insetGrouped)
            }
        }
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.primary.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.32), radius: 20, y: 2)
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .offset(y: max(0, listDragOffset))
        .confirmationDialog(
            quickDirectionsStation.map { "Directions to \($0.name)" } ?? "Directions",
            isPresented: Binding(get: { quickDirectionsStation != nil }, set: { if !$0 { quickDirectionsStation = nil } }),
            titleVisibility: .visible
        ) {
            if let station = quickDirectionsStation {
                if station.distanceMeters <= 5_000 {
                    Button("FuelTrax Turn-by-Turn") {
                        quickDirectionsStation = nil
                        if store.activeVehicles.count > 1 {
                            pendingNavigationStation = station
                        } else {
                            navigationVehicle = activeVehicle
                            navigatingStation = station
                        }
                    }
                }
                Button("Apple Maps") {
                    quickDirectionsStation = nil
                    let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude))
                    let item = MKMapItem(placemark: placemark)
                    item.name = station.name
                    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
                }
                Button("Google Maps") {
                    quickDirectionsStation = nil
                    if let url = URL(string: "comgooglemaps://?daddr=\(station.latitude),\(station.longitude)&directionsmode=driving"),
                       UIApplication.shared.canOpenURL(url) {
                        UIApplication.shared.open(url)
                    } else if let web = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(station.latitude),\(station.longitude)") {
                        UIApplication.shared.open(web)
                    }
                }
                Button("Waze") {
                    quickDirectionsStation = nil
                    if let url = URL(string: "waze://?ll=\(station.latitude),\(station.longitude)&navigate=yes"),
                       UIApplication.shared.canOpenURL(url) {
                        UIApplication.shared.open(url)
                    } else if let web = URL(string: "https://waze.com/ul?ll=\(station.latitude),\(station.longitude)&navigate=yes") {
                        UIApplication.shared.open(web)
                    }
                }
                Button("Cancel", role: .cancel) { quickDirectionsStation = nil }
            }
        }
    }

    private var gradeFilterStrip: some View {
        HStack(spacing: 4) {
            ForEach(availableGrades, id: \.self) { grade in
                let active = selectedGrade == grade
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.76)) {
                        selectedGrade = grade
                    }
                } label: {
                    Text(StationPumpPrices.shortGradeLabel(for: grade))
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .foregroundStyle(active ? Color.fuelYellow : .primary)
                        .background {
                            if active {
                                Capsule()
                                    .fill(Color.fuelInk)
                                    .matchedGeometryEffect(id: "activeGradePill", in: gradePillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        .animation(.spring(response: 0.32, dampingFraction: 0.76), value: availableGrades)
    }

    private func loadNearCurrentLocation(streetZoom: Bool = false) async {
        isLoading = true
        showSearchThisArea = false
        statusBanner = nil
        let fix = await tracking.requestImmediateLocationIfMissing(timeout: 3.0)
        let target = fix?.coordinate ?? Self.melbourneCenter
        userCoordinate = target
        if fix == nil {
            statusBanner = "Location unavailable — showing Melbourne."
        }
        await loadStations(
            near: target,
            radiusMeters: streetZoom ? 6_500 : 10_500,
            updateCamera: true,
            cameraSpanMeters: streetZoom ? 1_400 : 9_630
        )
    }

    private func loadStations(near center: CLLocationCoordinate2D, radiusMeters: Double, updateCamera: Bool, cameraSpanMeters: Double? = nil) async {
        isLoading = true
        showSearchThisArea = false
        lastSearchedCenter = center
        lastSearchedRadius = radiusMeters
        if updateCamera {
            let spanMeters = cameraSpanMeters ?? max(4_000, radiusMeters * 0.92)
            let region = MKCoordinateRegion(
                center: center,
                latitudinalMeters: spanMeters,
                longitudinalMeters: spanMeters
            )
            withAnimation(.easeInOut(duration: 0.35)) {
                cameraPosition = .region(region)
                visibleRegion = region
            }
        }

        do {
            if StationPumpPrices.isWithinVictoria(latitude: center.latitude, longitude: center.longitude) {
                outsideVictoria = false
                let fetched = try await StationPumpPrices.nearbyStations(
                    latitude: center.latitude,
                    longitude: center.longitude,
                    radiusMeters: radiusMeters,
                    maxResults: 140
                )
                stations = fetched
                if let currentSelected = selectedStation,
                   !fetched.contains(where: { $0.id == currentSelected.id }) {
                    selectedStation = nil
                }
                if fetched.isEmpty {
                    statusBanner = "No Victorian fuel stations found in this area."
                } else {
                    statusBanner = nil
                }
                scheduleBestValueCalculation()
            } else {
                outsideVictoria = true
                bestValueResult = nil
                isCalculatingBestValue = false
                let mapKitStations = try await fallbackMapKitStations(near: center, radius: radiusMeters)
                stations = mapKitStations
                statusBanner = "Live pump prices currently cover Victoria."
            }
        } catch {
            let mapKitStations = (try? await fallbackMapKitStations(near: center, radius: radiusMeters)) ?? []
            stations = mapKitStations
            statusBanner = "Couldn't load live prices right now."
        }
        isLoading = false
    }

    private func scheduleBestValueCalculation() {
        bestValueTask?.cancel()
        guard !outsideVictoria else {
            bestValueResult = nil
            isCalculatingBestValue = false
            return
        }
        let origin = userCoordinate ?? lastSearchedCenter ?? Self.melbourneCenter
        let grade = selectedGrade
        let vehicle = activeVehicle
        let pool = visibleViewportStations.filter { $0.quote(for: grade) != nil }
        guard !pool.isEmpty else {
            bestValueResult = nil
            isCalculatingBestValue = false
            return
        }

        let byPrice = pool.sorted { ($0.quote(for: grade)?.cents ?? .infinity) < ($1.quote(for: grade)?.cents ?? .infinity) }.prefix(8)
        let byDistance = pool.sorted { $0.distanceMeters < $1.distanceMeters }.prefix(4)
        var seen = Set<String>()
        let candidates = (Array(byPrice) + Array(byDistance)).filter { seen.insert($0.id).inserted }

        isCalculatingBestValue = true
        bestValueTask = Task {
            let results: [BestValueResult] = await withTaskGroup(of: BestValueResult?.self) { group in
                for station in candidates {
                    group.addTask {
                        guard let quote = station.quote(for: grade) else { return nil }
                        let routeMetrics = await Self.estimateRoute(
                            from: origin,
                            to: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude),
                            straightLineMeters: station.distanceMeters
                        )
                        let litresToDrive = Self.simulatedDriveLitres(
                            roadKm: routeMetrics.roadKm,
                            travelSeconds: routeMetrics.travelSeconds,
                            vehicle: vehicle
                        )
                        let pricePerLitre = quote.cents / 100.0
                        let driveCost = litresToDrive * pricePerLitre
                        let totalCost = (Self.assumedFillLitres * pricePerLitre) + driveCost
                        return BestValueResult(
                            station: station,
                            pumpCents: quote.cents,
                            roadKm: routeMetrics.roadKm,
                            driveCostAUD: driveCost,
                            totalCostAUD: totalCost
                        )
                    }
                }
                var collected: [BestValueResult] = []
                for await item in group {
                    if let item { collected.append(item) }
                }
                return collected
            }
            guard !Task.isCancelled else { return }
            let winner = results.min { lhs, rhs in
                if abs(lhs.totalCostAUD - rhs.totalCostAUD) > 0.01 {
                    return lhs.totalCostAUD < rhs.totalCostAUD
                }
                return lhs.roadKm < rhs.roadKm
            }
            withAnimation(.snappy(duration: 0.22)) {
                bestValueResult = winner
                isCalculatingBestValue = false
            }
        }
    }

    private static func estimateRoute(from origin: CLLocationCoordinate2D,
                                      to destination: CLLocationCoordinate2D,
                                      straightLineMeters: Double) async -> (roadKm: Double, travelSeconds: TimeInterval) {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.transportType = .automobile
        if let response = try? await MKDirections(request: request).calculate(),
           let route = response.routes.first {
            return (max(0.1, route.distance / 1_000.0), max(30, route.expectedTravelTime))
        }
        let fallbackKm = max(0.1, (straightLineMeters * 1.32) / 1_000.0)
        let fallbackSeconds = (fallbackKm / 38.0) * 3_600.0
        return (fallbackKm, max(30, fallbackSeconds))
    }

    private static func simulatedDriveLitres(roadKm: Double, travelSeconds: TimeInterval, vehicle: Vehicle?) -> Double {
        let combined = vehicle?.average ?? 8.5
        let cityRate = vehicle?.cityAverage ?? (combined * 1.18)
        let highwayRate = vehicle?.highwayAverage ?? (combined * 0.86)
        let isHybrid = vehicle?.usesHybridPowertrain == true

        let hours = max(travelSeconds / 3_600.0, 0.005)
        let avgSpeedKmh = roadKm / hours

        let highwayShare = min(1.0, max(0.0, (avgSpeedKmh - 35.0) / 50.0))
        let blendedRate = cityRate * (1.0 - highwayShare) + highwayRate * highwayShare

        let slowTrafficFactor = min(1.0, max(0.0, (55.0 - avgSpeedKmh) / 35.0))
        let estimatedIdleMinutes = (travelSeconds / 60.0) * slowTrafficFactor * 0.22
        let idleLitresPerHour = isHybrid ? 0.25 : 0.85
        let idleLitres = (estimatedIdleMinutes / 60.0) * idleLitresPerHour

        let urbanAccelerationFactor = 1.0 + (slowTrafficFactor * (isHybrid ? 0.03 : 0.07))
        return ((roadKm * blendedRate) / 100.0) * urbanAccelerationFactor + idleLitres
    }

    private func quickEstimatedTotalCost(for station: StationPumpPrices.NearbyStation) -> Double? {
        guard let quote = station.quote(for: selectedGrade) else { return nil }
        let roadKm = (station.distanceMeters * 1.32) / 1_000.0
        let travelSeconds = (roadKm / 38.0) * 3_600.0
        let driveLitres = Self.simulatedDriveLitres(roadKm: roadKm, travelSeconds: travelSeconds, vehicle: activeVehicle)
        let pricePerLitre = quote.cents / 100.0
        return (Self.assumedFillLitres + driveLitres) * pricePerLitre
    }

    private func fallbackMapKitStations(near center: CLLocationCoordinate2D, radius: Double) async throws -> [StationPumpPrices.NearbyStation] {
        let request = MKLocalPointsOfInterestRequest(center: center, radius: min(radius, 25_000))
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.gasStation])
        let response = try await MKLocalSearch(request: request).start()
        let origin = CLLocation(latitude: center.latitude, longitude: center.longitude)
        return response.mapItems.enumerated().compactMap { index, item in
            let loc: CLLocation?
            if #available(iOS 26.0, *) {
                loc = item.location
            } else {
                loc = item.placemark.location
            }
            guard let loc else { return nil }
            let coord = loc.coordinate
            return StationPumpPrices.NearbyStation(
                id: "mk-\(index)-\(coord.latitude)-\(coord.longitude)",
                name: item.name ?? "Fuel Station",
                brand: nil,
                latitude: coord.latitude,
                longitude: coord.longitude,
                distanceMeters: origin.distance(from: loc),
                quotes: [],
                boardDate: nil
            )
        }
        .sorted { $0.distanceMeters < $1.distanceMeters }
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters < 1_000 {
            return "\(Int(meters.rounded())) m"
        }
        return String(format: "%.1f km", meters / 1_000)
    }
}

private struct StationPricePin: View {
    let cents: Double?
    var isPremiumFallback: Bool = false
    let isSelected: Bool
    let isBestValue: Bool
    let isCheapest: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                Image(systemName: iconName)
                    .font(.system(size: isSelected ? 11 : 9, weight: .bold))
                Text(cents.map { String(format: "%.1f", $0) } ?? "-")
                    .font(.system(size: isSelected ? 13 : 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                if isPremiumFallback {
                    Text("P")
                        .font(.system(size: isSelected ? 9 : 8, weight: .black, design: .rounded))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(foregroundColor.opacity(0.20), in: Capsule())
                }
            }
            .padding(.horizontal, isSelected ? 9 : 7)
            .padding(.vertical, isSelected ? 6 : 4)
            .background(backgroundColor, in: Capsule())
            .foregroundStyle(foregroundColor)
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: isSelected ? 2.2 : 1.2)
            )
            .shadow(color: .black.opacity(isSelected ? 0.32 : 0.20), radius: isSelected ? 6 : 3, y: 2)

            TrianglePointer()
                .fill(backgroundColor)
                .frame(width: 10, height: 6)
        }
        .opacity(cents == nil && !isSelected ? 0.78 : 1.0)
        .scaleEffect(isSelected ? 1.15 : (isBestValue || isCheapest ? 1.06 : 1.0))
    }

    private var iconName: String {
        if isBestValue { return "checkmark.seal.fill" }
        if isCheapest { return "tag.fill" }
        return "fuelpump.fill"
    }

    private var backgroundColor: Color {
        if isBestValue { return Color.fuelApproveGreen }
        if isCheapest { return Color.fuelYellow }
        return Color.fuelInk
    }

    private var foregroundColor: Color {
        if isCheapest && !isBestValue { return Color.fuelInk }
        return .white
    }

    private var borderColor: Color {
        if isSelected { return Color.fuelInk }
        if isCheapest && !isBestValue { return Color.fuelInk.opacity(0.65) }
        return Color.white.opacity(0.85)
    }
}

private struct TrianglePointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Apple Maps–style 3-detent swipeable station detail sheet (Compact ↔ Split Medium ↔ Expanded).
private struct StationDetailSheet: View {
    let station: StationPumpPrices.NearbyStation
    let selectedGrade: String
    @Binding var detent: StationSheetDetent
    let isBestValue: Bool
    let isCheapest: Bool
    let bestValueDriveCost: Double?
    let onClose: () -> Void
    let onLogFillUp: (Double?) -> Void
    let onStartFuelTraxNav: () -> Void

    @State private var showUnavailable = false
    @State private var showDirectionsChooser = false
    @State private var dragOffset: CGFloat = 0
    @State private var lookAroundScene: MKLookAroundScene?
    @State private var aerialSnapshot: UIImage?
    @State private var loadingPhoto = false

    private var canUseFuelTraxNav: Bool {
        station.distanceMeters < 5_000
    }

    private var hasGoogleMaps: Bool {
        guard let url = URL(string: "comgooglemaps://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    private var hasWaze: Bool {
        guard let url = URL(string: "waze://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    private var primaryQuote: StationPumpPrices.Quote? {
        station.quote(for: selectedGrade) ?? station.quotes.first
    }

    private var availableGrades: [String] {
        StationPumpPrices.gradeOrder.filter { station.quote(for: $0) != nil }
    }

    private var unavailableGrades: [String] {
        StationPumpPrices.gradeOrder.filter { station.quote(for: $0) == nil }
    }

    private var resolvedSelectedID: String {
        station.quote(for: selectedGrade)?.id ?? selectedGrade
    }

    private var priceHistory: [StationPumpPrices.DailyPrice] {
        station.history(for: selectedGrade)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Generous full-width grabber bar (tappable & swipeable)
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 44, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .contentShape(Rectangle())
            .onTapGesture {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                    switch detent {
                    case .compact: detent = .medium
                    case .medium: detent = .expanded
                    case .expanded: detent = .medium
                    }
                }
            }
            .simultaneousGesture(detentDragGesture)

            Group {
                switch detent {
                case .compact:
                    compactBody
                        .contentShape(Rectangle())
                        .simultaneousGesture(detentDragGesture)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.98, anchor: .bottom)),
                            removal: .opacity
                        ))
                case .medium:
                    mediumBody
                        .contentShape(Rectangle())
                        .simultaneousGesture(detentDragGesture)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .bottom)),
                            removal: .opacity
                        ))
                case .expanded:
                    expandedBody
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .bottom)),
                            removal: .opacity
                        ))
                }
            }
            .animation(.interactiveSpring(response: 0.36, dampingFraction: 0.82), value: detent)
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: detent == .expanded ? 28 : 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: detent == .expanded ? 28 : 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: detent == .expanded ? 28 : 22, style: .continuous)
                .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(detent == .expanded ? 0.30 : 0.20), radius: detent == .expanded ? 20 : 14, y: 4)
        .scaleEffect(x: 1.0 - min(0.025, abs(dragOffset) / 1_600), y: 1.0)
        .offset(y: max(-48, min(70, dragOffset)))
        .animation(.interactiveSpring(response: 0.36, dampingFraction: 0.82), value: detent)
        .task(id: "\(station.id)-\(detent == .expanded)") {
            if detent == .expanded {
                await loadAppleMapsMedia()
            }
        }
    }

    private var detentDragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let dx = abs(value.translation.width)
                let dy = value.translation.height
                guard abs(dy) > dx * 1.2 else { return }
                dragOffset = dy * 0.45
            }
            .onEnded { value in
                let dx = abs(value.translation.width)
                let dy = value.translation.height
                let predicted = value.predictedEndTranslation.height
                let isVertical = abs(dy) > dx * 1.1
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    dragOffset = 0
                    guard isVertical else { return }
                    if dy < -30 || predicted < -65 {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        if detent == .compact { detent = .medium }
                        else if detent == .medium { detent = .expanded }
                    } else if dy > 30 || predicted > 65 {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        if detent == .expanded { detent = .medium }
                        else if detent == .medium { detent = .compact }
                    }
                }
            }
    }

    // MARK: - Compact Detent (Icon-only actions, best fuel price, station name — or full-width Directions chooser)
    @ViewBuilder
    private var compactBody: some View {
        if showDirectionsChooser {
            directionsChooserPanel(compact: true)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        } else {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(station.name)
                        .font(.headline)
                        .lineLimit(1)
                    if let quote = primaryQuote {
                        Text("\(quote.shortGrade) · \(String(format: "%.1f c/L", quote.cents))")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(isBestValue ? Color.fuelApproveGreen : Color.fuelAction)
                    } else {
                        Text("Price unavailable")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 6)

                // Icon-only action buttons (no text)
                Button {
                    onLogFillUp(primaryQuote?.cents)
                } label: {
                    Image(systemName: "fuelpump.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 38, height: 38)
                        .background(Color.fuelYellow, in: Circle())
                        .foregroundStyle(Color.fuelInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log Fill-Up")

                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                        showDirectionsChooser = true
                    }
                } label: {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 38, height: 38)
                        .background(Color(.secondarySystemGroupedBackground), in: Circle())
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Directions")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 32, height: 32)
                        .background(Color(.tertiarySystemFill), in: Circle())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Medium (Split Map) Detent
    private var mediumBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            stationHeader
            fuelSections
            actionButtons
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    // MARK: - Expanded Full Detail Detent (with Apple Maps Photos & Price Changes)
    private var expandedBody: some View {
        VStack(spacing: 0) {
            // Pinned top header is an easy, generous swipe-down target to collapse back to medium
            stationHeader
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .contentShape(Rectangle())
                .simultaneousGesture(detentDragGesture)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    appleMapsPhotoSection
                    actionButtons
                    fuelSections
                    priceChangesSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .frame(maxHeight: 490)
        }
    }

    private var stationHeader: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if isBestValue || isCheapest {
                    HStack(spacing: 6) {
                        if isBestValue {
                            Label("Best Value Nearby", systemImage: "checkmark.seal.fill")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.fuelApproveGreen, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        if isCheapest {
                            Label("Cheapest in View", systemImage: "tag.fill")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.fuelYellow, in: Capsule())
                                .foregroundStyle(Color.fuelInk)
                        }
                    }
                }
                Text(station.name)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if let brand = station.brand, !brand.isEmpty {
                        Text(brand)
                        Text("·")
                    }
                    Text(distanceText)
                    if let driveCost = bestValueDriveCost {
                        Text("·")
                        Text("~\(FuelFormat.money(driveCost)) drive")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close station details")
        }
    }

    private var fuelSections: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Available section (NO green outline)
            Text("Available")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if availableGrades.isEmpty {
                Text("No confirmed fuel prices reported for this station.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 8)], spacing: 8) {
                    ForEach(availableGrades, id: \.self) { gradeID in
                        if let quote = station.quote(for: gradeID) {
                            let isSelectedGrade = gradeID == resolvedSelectedID
                            VStack(alignment: .leading, spacing: 2) {
                                Text(quote.grade)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(isSelectedGrade ? Color.fuelInk.opacity(0.75) : .secondary)
                                    .lineLimit(1)
                                Text(String(format: "%.1f c/L", quote.cents))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(isSelectedGrade ? Color.fuelInk : .primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                isSelectedGrade ? Color.fuelYellow : Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                }
            }

            // Not available section (hidden/collapsed by default, red outline on items)
            if !unavailableGrades.isEmpty {
                DisclosureGroup(isExpanded: $showUnavailable) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 8)], spacing: 8) {
                        ForEach(unavailableGrades, id: \.self) { gradeID in
                            let gradeTitle = StationPumpPrices.Quote(id: gradeID, cents: 0, boardDate: "").grade
                            VStack(alignment: .leading, spacing: 2) {
                                Text(gradeTitle)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Text("-")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.red.opacity(0.75), lineWidth: 1.5)
                            )
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text("Not available (\(unavailableGrades.count))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if showDirectionsChooser {
            directionsChooserPanel(compact: false)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        } else {
            HStack(spacing: 10) {
                Button {
                    onLogFillUp(primaryQuote?.cents)
                } label: {
                    Label("Log Fill-Up", systemImage: "fuelpump.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.fuelYellow)
                .foregroundStyle(Color.fuelInk)

                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                        showDirectionsChooser = true
                    }
                } label: {
                    Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func directionsChooserPanel(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Directions to \(station.name)", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        showDirectionsChooser = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close directions options")
            }

            // Most prominent: FuelTrax Turn-by-turn (with prominent outline; only available < 5 km)
            Button {
                showDirectionsChooser = false
                onStartFuelTraxNav()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "location.north.fill")
                        .font(.headline)
                        .foregroundStyle(canUseFuelTraxNav ? Color.fuelYellow : .secondary)
                        .frame(width: 30, height: 30)
                        .background(canUseFuelTraxNav ? Color.fuelInk : Color(.tertiarySystemFill), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FuelTrax Turn-by-turn")
                            .font(.headline)
                            .foregroundStyle(canUseFuelTraxNav ? .primary : .secondary)
                        Text(canUseFuelTraxNav ? "Live map + fuel usage & CarPlay turns" : "Only available within 5 km")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(canUseFuelTraxNav ? Color.fuelAction : .secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    canUseFuelTraxNav ? Color.fuelYellow.opacity(0.16) : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(canUseFuelTraxNav ? Color.fuelYellow : Color.secondary.opacity(0.35), lineWidth: 2)
                )
            }
            .buttonStyle(.plain)
            .disabled(!canUseFuelTraxNav)

            // Navigation app buttons: Apple Maps, Google Maps, Waze
            HStack(spacing: 8) {
                navAppButton(title: "Apple Maps", symbol: "map.fill", installed: true, action: openInMaps)
                navAppButton(title: "Google Maps", symbol: "globe.asia.australia.fill", installed: hasGoogleMaps, action: openInGoogleMaps)
                navAppButton(title: "Waze", symbol: "car.front.waves.up.fill", installed: hasWaze, action: openInWaze)
            }
        }
        .padding(compact ? 4 : 12)
        .background(
            compact ? Color.clear : Color(.secondarySystemGroupedBackground).opacity(0.75),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }

    private func navAppButton(title: String, symbol: String, installed: Bool, action: @escaping () -> Void) -> some View {
        Button {
            if installed {
                showDirectionsChooser = false
                action()
            }
        } label: {
            VStack(spacing: 5) {
                if installed {
                    Image(systemName: symbol)
                        .font(.headline)
                        .foregroundStyle(Color.fuelAction)
                } else {
                    ZStack {
                        Image(systemName: "arrow.down.circle")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Rectangle()
                            .fill(Color.red)
                            .frame(width: 22, height: 2)
                            .rotationEffect(.degrees(-45))
                    }
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(installed ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 6)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.primary.opacity(installed ? 0.08 : 0.04), lineWidth: 0.8)
            )
            .opacity(installed ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!installed)
        .accessibilityLabel(installed ? title : "\(title), not installed")
    }

    @ViewBuilder
    private var appleMapsPhotoSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Apple Maps Preview")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if let lookAroundScene {
                LookAroundPreview(initialScene: lookAroundScene)
                    .frame(height: 175)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if let aerialSnapshot {
                Image(uiImage: aerialSnapshot)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 175)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                HStack(spacing: 8) {
                    if loadingPhoto {
                        ProgressView().controlSize(.small)
                        Text("Loading Apple Maps imagery...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "map")
                            .foregroundStyle(.secondary)
                        Text("Street imagery unavailable for this location.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 90)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var priceChangesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            let gradeTitle = primaryQuote?.grade ?? StationPumpPrices.shortGradeLabel(for: selectedGrade)
            HStack {
                Text("Recent Price Changes (\(gradeTitle))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                if let first = priceHistory.first, let last = priceHistory.last, priceHistory.count >= 2 {
                    let delta = last.cents - first.cents
                    if abs(delta) < 0.05 {
                        Text("Unchanged")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(String(format: "%@ %.1f c/L", delta < 0 ? "↓" : "↑", abs(delta)))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(delta < 0 ? Color.fuelApproveGreen : .red)
                    }
                }
            }

            if priceHistory.isEmpty {
                Text("No recent price history available for this grade.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                if priceHistory.count >= 2 {
                    Chart(priceHistory) { entry in
                        LineMark(
                            x: .value("Day", shortDay(entry.date)),
                            y: .value("c/L", entry.cents)
                        )
                        .foregroundStyle(Color.fuelAction)
                        .interpolationMethod(.catmullRom)
                        PointMark(
                            x: .value("Day", shortDay(entry.date)),
                            y: .value("c/L", entry.cents)
                        )
                        .foregroundStyle(Color.fuelAction)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 110)
                    .padding(10)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                VStack(spacing: 4) {
                    ForEach(priceHistory.reversed()) { entry in
                        HStack {
                            Text(entry.date)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.1f c/L", entry.cents))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
    }

    private func loadAppleMapsMedia() async {
        guard lookAroundScene == nil && aerialSnapshot == nil else { return }
        loadingPhoto = true
        defer { loadingPhoto = false }

        let coord = CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
        let lookRequest = MKLookAroundSceneRequest(coordinate: coord)
        if let scene = try? await lookRequest.scene {
            lookAroundScene = scene
            return
        }

        // Fallback: Apple Maps satellite/hybrid snapshot of the station
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: coord, latitudinalMeters: 220, longitudinalMeters: 220)
        options.mapType = .hybridFlyover
        options.size = CGSize(width: 640, height: 350)
        let snapshotter = MKMapSnapshotter(options: options)
        if let snapshot = try? await snapshotter.start() {
            aerialSnapshot = snapshot.image
        }
    }

    private func shortDay(_ iso: String) -> String {
        String(iso.suffix(5))
    }

    private var distanceText: String {
        if station.distanceMeters < 1_000 {
            return "\(Int(station.distanceMeters.rounded())) m away"
        }
        return String(format: "%.1f km away", station.distanceMeters / 1_000)
    }

    private func openInMaps() {
        let coordinate = CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = station.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    private func openInGoogleMaps() {
        let urlString = "comgooglemaps://?daddr=\(station.latitude),\(station.longitude)&directionsmode=driving"
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url)
        }
    }

    private func openInWaze() {
        let urlString = "waze://?ll=\(station.latitude),\(station.longitude)&navigate=yes"
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url)
        }
    }
}
