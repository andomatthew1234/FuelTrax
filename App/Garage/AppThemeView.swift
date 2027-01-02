import SwiftUI
import UIKit

private struct HomeScreenIcon: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let alternateName: String?
    let preview: String

    static let choices = [
        HomeScreenIcon(id: "classic", title: "Classic", alternateName: nil, preview: "IconPreviewClassic"),
        HomeScreenIcon(id: "gauge", title: "Gauge", alternateName: "Gauge", preview: "IconPreviewGauge"),
        HomeScreenIcon(id: "serviceStation", title: "Service Station", alternateName: "ServiceStation", preview: "IconPreviewServiceStation"),
        HomeScreenIcon(id: "switchback", title: "Switchback", alternateName: "Switchback", preview: "IconPreviewSwitchback"),
        HomeScreenIcon(id: "rally", title: "Rally", alternateName: "Rally", preview: "IconPreviewRally"),
        HomeScreenIcon(id: "reserve", title: "Reserve", alternateName: "Reserve", preview: "IconPreviewReserve")
    ]
}

enum AppAppearanceMode: String, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct AppThemeView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("fueltrax.appearanceMode") private var appearanceModeRaw = AppAppearanceMode.system.rawValue
    @State private var selectedName = UIApplication.shared.alternateIconName
    @State private var pendingID: String?
    @State private var changeError: String?

    private var appearanceMode: AppAppearanceMode {
        AppAppearanceMode(rawValue: appearanceModeRaw) ?? .system
    }

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Appearance (Light / Dark / System)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Appearance")
                            .font(.headline)
                        Text("Manually switch between Light and Dark mode, or follow your iPhone.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)

                    HStack(spacing: 10) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            let isSelected = appearanceMode == mode
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.snappy(duration: 0.22)) {
                                    appearanceModeRaw = mode.rawValue
                                }
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: mode.symbol)
                                        .font(.title3.weight(.semibold))
                                        .foregroundStyle(isSelected ? Color.fuelInk : .primary)
                                        .frame(width: 40, height: 40)
                                        .background(
                                            isSelected ? Color.fuelYellow : Color.primary.opacity(0.08),
                                            in: Circle()
                                        )
                                    Text(mode.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isSelected ? (colorScheme == .dark ? Color.fuelYellow : .primary) : .secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(isSelected ? Color.fuelYellow : cardBorder, lineWidth: isSelected ? 1.8 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("appearanceMode." + mode.rawValue)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Home Screen Icon")
                        .font(.headline)
                    Text("Choose the icon style shown on your iPhone Home Screen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(HomeScreenIcon.choices) { icon in
                        let selected = selectedName == icon.alternateName
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            select(icon)
                        } label: {
                            VStack(spacing: 10) {
                                ZStack(alignment: .topTrailing) {
                                    Image(icon.preview)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 68, height: 68)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        .shadow(color: .black.opacity(0.28), radius: 6, y: 3)
                                        .accessibilityHidden(true)

                                    if pendingID == icon.id {
                                        ProgressView()
                                            .controlSize(.small)
                                            .padding(4)
                                            .background(.ultraThinMaterial, in: Circle())
                                            .offset(x: 8, y: -8)
                                    } else if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(Color.fuelInk, Color.fuelYellow)
                                            .offset(x: 8, y: -8)
                                            .accessibilityHidden(true)
                                    }
                                }

                                Text(icon.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(selected ? (colorScheme == .dark ? Color.fuelYellow : Color.primary) : .primary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 16)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity)
                            .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(selected ? Color.fuelYellow : cardBorder, lineWidth: selected ? 1.8 : 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(pendingID != nil || !UIApplication.shared.supportsAlternateIcons)
                        .accessibilityLabel(Text(icon.title))
                        .accessibilityValue(selected ? "Selected" : "")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("appIcon." + icon.id)
                    }
                }

                if !UIApplication.shared.supportsAlternateIcons {
                    Text("Changing the Home Screen icon is unavailable on this device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("App Theme & Icons")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { selectedName = UIApplication.shared.alternateIconName }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { selectedName = UIApplication.shared.alternateIconName }
        }
        .alert("Couldn’t change the app icon", isPresented: Binding(
            get: { changeError != nil },
            set: { if !$0 { changeError = nil } }
        )) {
            Button("OK") { changeError = nil }
        } message: {
            Text(changeError ?? "")
        }
    }

    private func select(_ icon: HomeScreenIcon) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, pendingID == nil, app.alternateIconName != icon.alternateName else { return }
        pendingID = icon.id
        Task { @MainActor in
            do {
                try await app.setAlternateIconName(icon.alternateName)
            } catch {
                changeError = error.localizedDescription
            }
            selectedName = app.alternateIconName
            pendingID = nil
        }
    }
}
