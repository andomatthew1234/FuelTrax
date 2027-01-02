import SwiftUI
import ContactsUI
import CoreTransferable
import UniformTypeIdentifiers
import FuelCore
import FuelIntegrations

// MARK: - Tactile Animation & Visual Components

private struct SplitPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

private func splitSegmentColor(at index: Int) -> Color {
    let palette: [Color] = [
        Color.fuelYellow,
        Color(red: 0.24, green: 0.84, blue: 0.44),
        Color(red: 0.25, green: 0.64, blue: 1.0),
        Color(red: 1.0, green: 0.56, blue: 0.24),
        Color(red: 0.72, green: 0.48, blue: 1.0),
        Color(red: 1.0, green: 0.38, blue: 0.58)
    ]
    return palette[index % palette.count]
}

private struct ProportionalSplitBar: View {
    let participants: [SplitParticipant]
    let height: CGFloat

    private var total: Double {
        participants.reduce(0) { $0 + max(0, $1.amountAUD) }
    }

    var body: some View {
        GeometryReader { geo in
            let sum = total
            HStack(spacing: 3) {
                if sum <= 0.005 || participants.isEmpty {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                } else {
                    ForEach(Array(participants.enumerated()), id: \.element.id) { idx, person in
                        let fraction = max(0, person.amountAUD) / sum
                        if fraction > 0.001 {
                            Capsule()
                                .fill(splitSegmentColor(at: idx))
                                .frame(width: max(8, (geo.size.width - CGFloat(max(0, participants.count - 1)) * 3) * fraction))
                        }
                    }
                }
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.78), value: participants.map(\.amountAUD))
        }
        .frame(height: height)
    }
}

private struct SplitConfettiBurst: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let angle = Double(i) * (360.0 / 14.0) * .pi / 180.0
                let radius: CGFloat = animate ? CGFloat(44 + (i % 3) * 18) : 4
                Circle()
                    .fill(splitSegmentColor(at: i))
                    .frame(width: animate ? 5 : 9, height: animate ? 5 : 9)
                    .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                    .opacity(animate ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.65)) {
                animate = true
            }
        }
    }
}

// MARK: - Transferable Exports (PNG Split Receipt Card & CSV Ledger)

struct SplitCSVExport: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in
            Data(file.text.utf8)
        }
        .suggestedFileName("FuelTrax-splits.csv")
    }
}

struct SharedSplitCardImage: Transferable {
    let split: TripSplit
    let payIDProfile: SplitPayIDProfile?

    @MainActor
    func renderPNG() -> Data {
        let renderer = ImageRenderer(content: SplitShareCardGraphic(split: split, payIDProfile: payIDProfile))
        renderer.scale = 3.0
        return renderer.uiImage?.pngData() ?? Data()
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            await item.renderPNG()
        }
        .suggestedFileName("FuelTrax-split.png")
    }
}

private struct SplitShareCardGraphic: View {
    let split: TripSplit
    let payIDProfile: SplitPayIDProfile?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("FUELTRAX SPLIT")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(Color.fuelYellow)
                    Text(split.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text(split.category.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.fuelYellow, in: Capsule())
            }

            HStack(alignment: .firstTextBaseline) {
                Text(FuelFormat.money(split.totalAUD))
                    .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer()
                Text("Paid by \(split.paidByName)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }

            Divider().overlay(Color.white.opacity(0.18))

            VStack(spacing: 8) {
                ForEach(split.participants) { p in
                    HStack {
                        Text(p.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        if p.id == split.paidByID {
                            Text("PAID")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.fuelInk)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.fuelYellow, in: Capsule())
                        } else if p.isSettled {
                            Text("SETTLED")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.green)
                        }
                        Spacer()
                        Text(FuelFormat.money(p.amountAUD))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.fuelYellow)
                    }
                }
            }

            if split.includePayIDInShare, let line = payIDProfile?.formattedLine {
                Text(line)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(20)
        .frame(width: 340)
        .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Native iPhone Contacts Picker (Zero Permission Prompt)

private struct ContactPersonPicker: UIViewControllerRepresentable {
    let onSelect: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onSelect: (String) -> Void
        init(onSelect: @escaping (String) -> Void) { self.onSelect = onSelect }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let full = [contact.givenName, contact.familyName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let chosen = full.isEmpty ? contact.organizationName : full
            if !chosen.isEmpty {
                onSelect(chosen)
            }
        }
    }
}

// MARK: - Trip Receipt Split Card (Shown immediately after a drive finishes on Receipt)

struct TripReceiptSplitCard: View {
    let trip: Trip
    let vehicleName: String
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSplitSheet = false
    @State private var showBalances = false
    @State private var paymentTarget: SplitParticipant?
    @State private var renameTarget: SplitParticipant?
    @State private var renameText = ""
    @State private var toastMessage: String?
    @State private var lastSettledAllSplitID: UUID?
    @State private var showConfetti = false

    private var existingSplit: TripSplit? {
        social.split(for: trip.id)
    }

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

    private var tripTitle: String {
        trip.tag.isEmpty ? vehicleName : trip.tag
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let split = existingSplit {
                activeSplitSummary(split)
            } else {
                unsplitPromptCard
            }

            if let toast = toastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accentGreen)
                    Text(toast)
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if let undoID = lastSettledAllSplitID {
                        Button("Undo") {
                            social.unsettleAll(splitID: undoID)
                            lastSettledAllSplitID = nil
                            withAnimation { toastMessage = nil }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelAction)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(accentGreen.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(existingSplit != nil ? Color.fuelYellow.opacity(0.55) : cardBorder, lineWidth: 1)
        )
        .animation(.snappy(duration: 0.24), value: existingSplit?.id)
        .animation(.snappy(duration: 0.22), value: toastMessage)
        .sheet(isPresented: $showSplitSheet) {
            TripSplitSheet(
                tripID: trip.id,
                defaultTitle: tripTitle,
                defaultFuelCost: trip.cost ?? 0,
                distanceKM: trip.km,
                existingSplit: existingSplit
            )
        }
        .sheet(isPresented: $showBalances) {
            SplitBalancesSheet()
        }
        .sheet(item: $paymentTarget) { person in
            if let split = existingSplit {
                RecordPaymentSheet(split: split, participant: person) { amt, method in
                    social.recordPayment(splitID: split.id, participantID: person.id, amount: amt, method: method)
                    showToast("Recorded \(FuelFormat.money(amt)) from \(person.name) via \(method.rawValue)")
                    if social.split(for: trip.id)?.isAllSettled == true { triggerSettledCelebration() }
                }
            }
        }
        .alert("Rename Person", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let target = renameTarget, let split = existingSplit {
                    social.renameParticipant(splitID: split.id, participantID: target.id, newName: renameText)
                    showToast("Renamed to \(renameText)")
                }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        }
        .overlay {
            if showConfetti {
                SplitConfettiBurst()
            }
        }
    }

    private var unsplitPromptCard: some View {
        let cost = trip.cost ?? 0
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.fuelYellow.opacity(0.16))
                        .frame(width: 42, height: 42)
                    Image(systemName: "person.2.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelInk)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Split this drive")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(cost > 0 ? "Divide \(FuelFormat.money(cost)) fuel cost with passengers" : "Divide this drive's fuel bill with friends")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    showSplitSheet = true
                } label: {
                    Text("Split")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.fuelYellow, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("receiptSplitButton")
            }

            // 1-Tap Quick Split Presets & Saved Crews
            if cost > 0.01 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        quickSplitPill(label: "2 ways · \(FuelFormat.money(cost / 2))") {
                            social.quickSplit(tripID: trip.id, title: tripTitle, costAUD: cost, distanceKM: trip.km, wayCount: 2)
                            showToast("Split 2 ways (\(FuelFormat.money(cost / 2)) each)")
                        }
                        quickSplitPill(label: "3 ways · \(FuelFormat.money(cost / 3))") {
                            social.quickSplit(tripID: trip.id, title: tripTitle, costAUD: cost, distanceKM: trip.km, wayCount: 3)
                            showToast("Split 3 ways (\(FuelFormat.money(cost / 3)) each)")
                        }
                        ForEach(social.savedCrews.prefix(3)) { crew in
                            let count = crew.members.count + 1
                            quickSplitPill(label: "\(crew.name) · \(FuelFormat.money(cost / Double(count)))", highlighted: crew.isDefaultCarpool) {
                                social.quickSplit(tripID: trip.id, title: tripTitle, costAUD: cost, distanceKM: trip.km, crew: crew)
                                showToast("Split with \(crew.name)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func quickSplitPill(label: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: highlighted ? "star.fill" : "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                Text(label)
                    .font(.caption2.weight(.bold).monospacedDigit())
            }
            .foregroundStyle(highlighted ? Color.fuelInk : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(highlighted ? Color.fuelYellow : Color.primary.opacity(0.07), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func activeSplitSummary(_ split: TripSplit) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                HStack(spacing: 8) {
                    Image(systemName: split.category.symbol)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(width: 26, height: 26)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(split.category.rawValue) · \(split.mode.rawValue)")
                            .font(.subheadline.weight(.bold))
                        Text("Paid by \(split.paidByName) · \(FuelFormat.money(split.totalAUD))\(split.isReturnTrip ? " (Return)" : "")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if split.isAllSettled {
                    Label("Settled", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accentGreen)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accentGreen.opacity(0.14), in: Capsule())
                } else {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        lastSettledAllSplitID = split.id
                        withAnimation(.snappy(duration: 0.28)) {
                            social.settleAll(splitID: split.id, method: .payID)
                        }
                        triggerSettledCelebration()
                        showToast("Marked everyone settled", keepUndo: true)
                    } label: {
                        Text("Settle All")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.fuelYellow, in: Capsule())
                    }
                    .buttonStyle(SplitPressButtonStyle())
                }
            }

            // Animated Proportional Split Bar + Collection Progress
            ProportionalSplitBar(participants: split.participants, height: 6)

            Divider()

            VStack(spacing: 10) {
                ForEach(split.participants) { person in
                    let isPayer = person.id == split.paidByID
                    VStack(spacing: 5) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(isPayer ? Color.fuelYellow : Color.primary.opacity(0.10))
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Text(String(person.name.prefix(1)).uppercased())
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(isPayer ? Color.fuelInk : .primary)
                                )

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(person.name)
                                        .font(.subheadline.weight(.semibold))
                                    if isPayer {
                                        Text("PAID")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(Color.fuelInk)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.fuelYellow, in: Capsule())
                                    } else if let method = person.paymentMethod, person.isSettled || person.paidAmountAUD > 0 {
                                        Text(method.rawValue)
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.primary.opacity(0.07), in: Capsule())
                                    }
                                }
                                if !isPayer {
                                    if person.isSettled || person.remainingAUD < 0.005 {
                                        Text("Settled with \(split.paidByName)")
                                            .font(.caption2)
                                            .foregroundStyle(accentGreen)
                                    } else if person.paidAmountAUD > 0.005 {
                                        Text("Paid \(FuelFormat.money(person.paidAmountAUD)) · \(FuelFormat.money(person.remainingAUD)) left")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                    } else {
                                        Text("Owes \(split.paidByName)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            Spacer()

                            Text(FuelFormat.money(person.amountAUD))
                                .font(.fuelReading(.subheadline, weight: .bold))
                                .foregroundStyle(person.isSettled && !isPayer ? .secondary : .primary)
                                .strikethrough(person.isSettled && !isPayer, color: .secondary)

                            if !isPayer {
                                Menu {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.snappy(duration: 0.24)) {
                                            social.toggleSettled(splitID: split.id, participantID: person.id, method: .payID)
                                        }
                                        if social.split(for: trip.id)?.isAllSettled == true { triggerSettledCelebration() }
                                        showToast(person.isSettled ? "Reopened \(person.name)" : "Marked \(person.name) paid")
                                    } label: {
                                        Label(person.isSettled ? "Mark Unpaid" : "Mark Paid in Full", systemImage: person.isSettled ? "arrow.uturn.backward" : "checkmark.circle.fill")
                                    }
                                    if !person.isSettled {
                                        Button {
                                            paymentTarget = person
                                        } label: {
                                            Label("Record Partial Payment...", systemImage: "banknote")
                                        }
                                        Button {
                                            UIPasteboard.general.string = split.reminderText(for: person, payIDProfile: social.payIDProfile)
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            showToast("Copied reminder for \(person.name)")
                                        } label: {
                                            Label("Copy Reminder & PayID", systemImage: "doc.on.doc")
                                        }
                                    }
                                    Button {
                                        renameText = person.name
                                        renameTarget = person
                                    } label: {
                                        Label("Rename \(person.name)", systemImage: "pencil")
                                    }
                                } label: {
                                    Text(person.isSettled ? "Paid" : (person.paidAmountAUD > 0 ? "Part" : "Settle"))
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(person.isSettled ? accentGreen : Color.fuelInk)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(
                                            person.isSettled ? accentGreen.opacity(0.14) : Color.fuelYellow,
                                            in: Capsule()
                                        )
                                }
                            }
                        }

                        // Partial payment progress bar
                        if !isPayer && !person.isSettled && person.paidAmountAUD > 0.005 {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.primary.opacity(0.08))
                                    Capsule()
                                        .fill(accentGreen)
                                        .frame(width: geo.size.width * person.paymentProgress)
                                }
                            }
                            .frame(height: 4)
                            .padding(.leading, 38)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    showSplitSheet = true
                } label: {
                    Label("Edit", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                ShareLink(item: split.shareSummaryText(payIDProfile: social.payIDProfile)) {
                    Label("Text", systemImage: "message.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                let cardImg = SharedSplitCardImage(split: split, payIDProfile: social.payIDProfile)
                ShareLink(item: cardImg, preview: SharePreview("FuelTrax Split Card", image: cardImg)) {
                    Label("Card", systemImage: "photo")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    showBalances = true
                } label: {
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 34)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("All split balances")
            }
            .padding(.top, 2)
        }
    }

    private func triggerSettledCelebration() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showConfetti = true
        Task {
            try? await Task.sleep(nanoseconds: 750_000_000)
            await MainActor.run { showConfetti = false }
        }
    }

    private func showToast(_ text: String, keepUndo: Bool = false) {
        if !keepUndo { lastSettledAllSplitID = nil }
        withAnimation { toastMessage = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            await MainActor.run {
                if toastMessage == text {
                    withAnimation {
                        toastMessage = nil
                        lastSettledAllSplitID = nil
                    }
                }
            }
        }
    }
}

// MARK: - Splitwise-Inspired Trip Split Sheet (30-Feature Pro Edition)

struct TripSplitSheet: View {
    let tripID: UUID?
    let linkedTripIDs: [UUID]
    let defaultTitle: String
    let defaultFuelCost: Double
    let distanceKM: Double?
    let preselectedPeople: [(id: String, name: String)]
    let existingSplit: TripSplit?

    @ObservedObject private var social = SocialStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var titleText: String
    @State private var fuelCostText: String
    @State private var extraItems: [SplitExtraItem]
    @State private var showExtraAdder = false
    @State private var newExtraTitle = ""
    @State private var newExtraAmount = ""
    @State private var mode: SplitMode
    @State private var category: SplitCategory
    @State private var roundingMode: SplitRoundingMode
    @State private var driverPerk: DriverSplitPerk
    @State private var isReturnTrip: Bool
    @State private var wearRateCentsPerKM: Double
    @State private var includePayID: Bool
    @State private var postToSocials = false
    @State private var paidByID: String
    @State private var participants: [SplitParticipant]
    @State private var customPersonName = ""
    @State private var notesText: String
    @State private var showContactPicker = false
    @State private var showSaveCrewAlert = false
    @State private var newCrewName = ""
    @State private var saveCrewAsDefault = false
    @State private var showPayIDSetup = false
    @State private var showMoreOptions = false
    @State private var toastText: String?
    @State private var customInputStrings: [String: String] = [:]
    @Namespace private var modePillNS
    @Namespace private var categoryPillNS

    init(tripID: UUID? = nil,
         linkedTripIDs: [UUID] = [],
         defaultTitle: String,
         defaultFuelCost: Double,
         distanceKM: Double? = nil,
         preselectedPeople: [(id: String, name: String)] = [],
         existingSplit: TripSplit? = nil) {
        self.tripID = tripID
        self.linkedTripIDs = linkedTripIDs
        self.defaultTitle = defaultTitle
        self.defaultFuelCost = defaultFuelCost
        self.distanceKM = distanceKM
        self.preselectedPeople = preselectedPeople
        self.existingSplit = existingSplit

        if let existing = existingSplit {
            _titleText = State(initialValue: existing.title)
            _fuelCostText = State(initialValue: String(format: "%.2f", existing.fuelCostAUD))
            var extras = existing.extraItems
            if extras.isEmpty && existing.extrasAUD > 0.005 {
                extras = [SplitExtraItem(title: "Tolls / Extras", amountAUD: existing.extrasAUD)]
            }
            _extraItems = State(initialValue: extras)
            _mode = State(initialValue: existing.mode)
            _category = State(initialValue: existing.category)
            _roundingMode = State(initialValue: existing.roundingMode)
            _driverPerk = State(initialValue: existing.driverPerk)
            _isReturnTrip = State(initialValue: existing.isReturnTrip)
            _wearRateCentsPerKM = State(initialValue: existing.wearRateCentsPerKM)
            _includePayID = State(initialValue: existing.includePayIDInShare)
            _paidByID = State(initialValue: existing.paidByID)
            _participants = State(initialValue: existing.participants)
            _notesText = State(initialValue: existing.notes)
            let hasAdvanced = existing.mode != .equal || existing.driverPerk != .none || existing.roundingMode != .exact || existing.isReturnTrip || !extras.isEmpty || existing.wearRateCentsPerKM > 0
            _showMoreOptions = State(initialValue: hasAdvanced)
        } else {
            _titleText = State(initialValue: defaultTitle)
            _fuelCostText = State(initialValue: defaultFuelCost > 0 ? String(format: "%.2f", defaultFuelCost) : "")
            _extraItems = State(initialValue: [])
            _mode = State(initialValue: .equal)
            _category = State(initialValue: .carpool)
            _roundingMode = State(initialValue: .exact)
            _driverPerk = State(initialValue: .none)
            _isReturnTrip = State(initialValue: false)
            _wearRateCentsPerKM = State(initialValue: 0)
            _includePayID = State(initialValue: SocialStore.shared.payIDProfile.autoInclude)
            _paidByID = State(initialValue: "me")
            _notesText = State(initialValue: "")

            var initial: [SplitParticipant] = [
                SplitParticipant(id: "me", name: "You", isCurrentUser: true, amountAUD: 0, customValue: 1, isSettled: true)
            ]
            for person in preselectedPeople where person.id != "me" {
                if !initial.contains(where: { $0.id == person.id }) {
                    initial.append(SplitParticipant(id: person.id, name: person.name, isCurrentUser: false, amountAUD: 0, customValue: 1))
                }
            }
            _participants = State(initialValue: initial)
        }
    }

    private var rawFuelCost: Double {
        max(0, Double(fuelCostText.replacingOccurrences(of: ",", with: ".")) ?? 0)
    }

    private var effectiveKM: Double {
        max(0, (distanceKM ?? 0) * (isReturnTrip ? 2.0 : 1.0))
    }

    private var wearBufferAUD: Double {
        (wearRateCentsPerKM / 100.0) * effectiveKM
    }

    private var effectiveFuelAUD: Double {
        rawFuelCost * (isReturnTrip ? 2.0 : 1.0) + wearBufferAUD
    }

    private var extrasTotalAUD: Double {
        extraItems.reduce(0) { $0 + max(0, $1.amountAUD) }
    }

    private var totalBill: Double {
        effectiveFuelAUD + extrasTotalAUD
    }

    private var computedParticipants: [SplitParticipant] {
        guard !participants.isEmpty else { return [] }
        var result: [SplitParticipant]
        switch mode {
        case .equal:
            // Apply Driver Perk (Standard, Driver 50%, Driver Free)
            let weights: [Double] = participants.map { p in
                if p.id == "me" && participants.count > 1 {
                    switch driverPerk {
                    case .none: return 1.0
                    case .halfOff: return 0.5
                    case .free: return 0.0
                    }
                }
                return 1.0
            }
            let totalWeight = weights.reduce(0, +)
            if totalWeight <= 0 {
                result = participants.map { var c = $0; c.amountAUD = 0; return c }
            } else {
                let totalCents = Int((totalBill * 100.0).rounded())
                var assigned = 0
                result = participants.enumerated().map { idx, p in
                    var copy = p
                    let isLastActive = idx == participants.lastIndex(where: { _ in true })
                    if weights[idx] == 0 {
                        copy.amountAUD = 0
                    } else if isLastActive {
                        copy.amountAUD = Double(max(0, totalCents - assigned)) / 100.0
                    } else {
                        let cents = Int((Double(totalCents) * (weights[idx] / totalWeight)).rounded())
                        assigned += cents
                        copy.amountAUD = Double(cents) / 100.0
                    }
                    return copy
                }
            }
        case .exact:
            result = participants.map { p in
                var copy = p
                copy.amountAUD = max(0, p.customValue)
                return copy
            }
        case .percentage:
            result = participants.map { p in
                var copy = p
                copy.amountAUD = ((totalBill * max(0, p.customValue) / 100.0) * 100.0).rounded() / 100.0
                return copy
            }
        case .shares, .byKM:
            let totalUnits = participants.reduce(0.0) { $0 + max(0, $1.customValue) }
            guard totalUnits > 0 else {
                return participants.map { var c = $0; c.amountAUD = 0; return c }
            }
            let totalCents = Int((totalBill * 100.0).rounded())
            var assignedCents = 0
            result = participants.enumerated().map { idx, p in
                var copy = p
                let unit = max(0, p.customValue)
                if idx == participants.count - 1 {
                    copy.amountAUD = Double(max(0, totalCents - assignedCents)) / 100.0
                } else {
                    let cents = Int((Double(totalCents) * (unit / totalUnits)).rounded())
                    assignedCents += cents
                    copy.amountAUD = Double(cents) / 100.0
                }
                return copy
            }
        }

        // Apply optional rounding (Nearest $1 / Nearest $5) to non-payer shares
        if roundingMode != .exact && mode != .exact {
            result = result.map { p in
                var copy = p
                if copy.id != paidByID && copy.amountAUD > 0.005 {
                    copy.amountAUD = roundingMode.apply(copy.amountAUD)
                }
                return copy
            }
        }
        return result
    }

    private var validationStatus: (isValid: Bool, message: String) {
        guard !participants.isEmpty else { return (false, "Select at least 1 person") }
        guard totalBill > 0 else { return (false, "Enter a trip cost above $0.00") }
        switch mode {
        case .equal:
            let perkNote = driverPerk == .none ? "" : " · \(driverPerk.rawValue)"
            return (true, "Split across \(participants.count) \(participants.count == 1 ? "person" : "people")\(perkNote)")
        case .exact:
            let sum = participants.reduce(0.0) { $0 + max(0, $1.customValue) }
            let diff = totalBill - sum
            if abs(diff) < 0.01 { return (true, "Exact amounts balanced") }
            return diff > 0
                ? (false, "\(FuelFormat.money(diff)) left to assign")
                : (false, "\(FuelFormat.money(abs(diff))) over total")
        case .percentage:
            let sum = participants.reduce(0.0) { $0 + max(0, $1.customValue) }
            let diff = 100.0 - sum
            if abs(diff) < 0.1 { return (true, "100% allocated") }
            return diff > 0
                ? (false, String(format: "%.0f%% left to assign", diff))
                : (false, String(format: "%.0f%% over 100%%", abs(diff)))
        case .shares:
            let sum = participants.reduce(0.0) { $0 + max(0, $1.customValue) }
            return sum > 0 ? (true, String(format: "%.1f total shares", sum)) : (false, "Assign at least 1 share")
        case .byKM:
            let sum = participants.reduce(0.0) { $0 + max(0, $1.customValue) }
            return sum > 0 ? (true, String(format: "%.1f passenger-km total", sum)) : (false, "Enter km ridden per person")
        }
    }

    private var payerName: String {
        participants.first(where: { $0.id == paidByID })?.name ?? "You"
    }

    private var previewSplit: TripSplit {
        TripSplit(
            id: existingSplit?.id ?? UUID(),
            tripID: tripID,
            linkedTripIDs: linkedTripIDs.isEmpty ? (existingSplit?.linkedTripIDs ?? []) : linkedTripIDs,
            title: titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? defaultTitle : titleText,
            date: existingSplit?.date ?? .now,
            fuelCostAUD: rawFuelCost,
            extrasAUD: extrasTotalAUD,
            extraItems: extraItems,
            distanceKM: distanceKM,
            paidByID: paidByID,
            paidByName: payerName,
            mode: mode,
            category: category,
            roundingMode: roundingMode,
            driverPerk: driverPerk,
            isReturnTrip: isReturnTrip,
            wearRateCentsPerKM: wearRateCentsPerKM,
            includePayIDInShare: includePayID,
            participants: computedParticipants,
            notes: notesText
        )
    }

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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    billHeroCard
                    peoplePickerCard
                    everyonePaysCard
                    owesSummaryCard

                    // Express Progressive Disclosure: Tuck power options behind a single crisp toggle
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                            showMoreOptions.toggle()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text(showMoreOptions ? "Hide options" : "More options")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            if !showMoreOptions {
                                Text("Modes · Extras · Perks · PayID")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: showMoreOptions ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(SplitPressButtonStyle())

                    if showMoreOptions {
                        VStack(alignment: .leading, spacing: 12) {
                            splitModeCard
                            quickAdjustmentsStrip
                            if showExtraAdder || !extraItems.isEmpty {
                                itemisedExtrasCard
                            }
                            optionsAndNotesCard
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 110)
            }
            .background(Color(.systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .top) {
                if let toastText {
                    Text(toastText)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.fuelYellow, in: Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .navigationTitle("Split Fuel Bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Text(FuelFormat.money(totalBill))
                        .font(.headline.monospacedDigit())
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(Color.fuelAction)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if let existing = existingSplit {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Delete", role: .destructive) {
                            social.deleteSplit(id: existing.id)
                            dismiss()
                        }
                        .foregroundStyle(.red)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomActionBar
            }
            .sheet(isPresented: $showContactPicker) {
                ContactPersonPicker { name in
                    addParticipantByName(name)
                }
            }
            .sheet(isPresented: $showPayIDSetup) {
                PayIDSetupSheet()
            }
            .alert("Save Passenger Crew", isPresented: $showSaveCrewAlert) {
                TextField("Crew name (e.g. Work Carpool)", text: $newCrewName)
                Button("Save as Default Carpool") {
                    social.saveCrew(name: newCrewName, participants: participants, isDefaultCarpool: true)
                    showToast("Saved \(newCrewName) as default carpool")
                    newCrewName = ""
                }
                Button("Save Crew") {
                    social.saveCrew(name: newCrewName, participants: participants, isDefaultCarpool: false)
                    showToast("Saved crew \"\(newCrewName)\"")
                    newCrewName = ""
                }
                Button("Cancel", role: .cancel) { newCrewName = "" }
            } message: {
                Text("Reuse this group in 1 tap on future drives.")
            }
        }
    }

    // MARK: 1. Bill Hero Card (Total + Paid By + Return ×2 + Per-Person Telemetry)

    private var billHeroCard: some View {
        let perPerson = participants.isEmpty ? 0 : (totalBill / Double(participants.count))
        let per100KM = effectiveKM > 0.5 && !participants.isEmpty
            ? (perPerson / effectiveKM) * 100.0
            : nil

        return VStack(alignment: .leading, spacing: 12) {
            // Editable Split Title
            HStack(spacing: 6) {
                Image(systemName: category.symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelYellow)
                TextField("Drive title...", text: $titleText)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .submitLabel(.done)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TOTAL TO SPLIT")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(Color.fuelYellow)
                    Text(FuelFormat.money(totalBill))
                        .font(.fuelReading(.largeTitle, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    HStack(spacing: 6) {
                        Text("\(FuelFormat.money(perPerson))/person")
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.fuelYellow.opacity(0.95))
                        if let p100 = per100KM {
                            Text("·")
                            Text("\(FuelFormat.money(p100))/100 km ea")
                        }
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.70))
                }
                Spacer()
                Menu {
                    ForEach(participants) { person in
                        Button {
                            paidByID = person.id
                        } label: {
                            HStack {
                                Text(person.name)
                                if paidByID == person.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("PAID BY")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.6))
                        HStack(spacing: 4) {
                            Text(payerName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.fuelInk)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.fuelYellow, in: Capsule())
                    }
                }
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fuel ($)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.65))
                    TextField("0.00", text: $fuelCostText)
                        .keyboardType(.decimalPad)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.22)) { isReturnTrip.toggle() }
                } label: {
                    VStack(spacing: 2) {
                        Text("×2")
                            .font(.subheadline.weight(.bold))
                        Text("Return")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(isReturnTrip ? Color.fuelInk : .white)
                    .frame(width: 68, height: 42)
                    .background(isReturnTrip ? Color.fuelYellow : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 16)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.22)) { showExtraAdder.toggle() }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("Extras")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(!extraItems.isEmpty || showExtraAdder ? Color.fuelInk : Color.fuelYellow)
                    .frame(width: 68, height: 42)
                    .background(!extraItems.isEmpty || showExtraAdder ? Color.fuelYellow : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(SplitPressButtonStyle())
                .padding(.top, 16)
            }

            // Live Animated Proportional Split Bar
            ProportionalSplitBar(participants: computedParticipants, height: 7)
                .padding(.top, 2)
        }
        .padding(16)
        .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
    }

    // MARK: 2. People Picker (You + Friends + Saved Crews + iPhone Contacts + Custom)

    private var peoplePickerCard: some View {
        let allFriends = social.visibleFriends
        let recentPeople = social.recentSplitPeople.filter { r in
            !allFriends.contains(where: { $0.id == r.id })
        }
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Split between")
                    .font(.headline)
                Spacer()
                if participants.count >= 2 {
                    Button {
                        showSaveCrewAlert = true
                    } label: {
                        Label("Save Crew", systemImage: "person.3.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                    }
                    .buttonStyle(SplitPressButtonStyle())
                }
            }

            // Saved Crews 1-tap row
            if !social.savedCrews.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(social.savedCrews) { crew in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                    applyCrew(crew)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: crew.isDefaultCarpool ? "star.fill" : "person.3.fill")
                                        .font(.system(size: 10, weight: .bold))
                                    Text(crew.name)
                                        .font(.caption.weight(.bold))
                                }
                                .foregroundStyle(Color.fuelInk)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.fuelYellow.opacity(0.85), in: Capsule())
                            }
                            .buttonStyle(SplitPressButtonStyle())
                        }
                    }
                }
            }

            // Quick-toggle chips: You + Friends + Recently Split People + Active Guests
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    personChip(id: "me", name: "You", isCurrentUser: true)
                    ForEach(allFriends) { friend in
                        personChip(id: friend.id, name: friend.name, isCurrentUser: false)
                    }
                    ForEach(recentPeople) { recent in
                        personChip(id: recent.id, name: recent.name, isCurrentUser: false)
                    }
                    ForEach(participants.filter { p in
                        p.id != "me"
                        && !allFriends.contains(where: { $0.id == p.id })
                        && !recentPeople.contains(where: { $0.id == p.id })
                    }) { guest in
                        personChip(id: guest.id, name: guest.name, isCurrentUser: false)
                    }
                }
                .padding(.vertical, 2)
                .animation(.spring(response: 0.30, dampingFraction: 0.78), value: participants.map(\.id))
            }

            // Add custom passenger OR pick from iPhone Contacts
            HStack(spacing: 8) {
                TextField("Add person (e.g. Sam, Mum)...", text: $customPersonName)
                    .font(.subheadline)
                    .submitLabel(.done)
                    .onSubmit {
                        addParticipantByName(customPersonName)
                        customPersonName = ""
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    addParticipantByName(customPersonName)
                    customPersonName = ""
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(width: 38, height: 38)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(customPersonName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(customPersonName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showContactPicker = true
                } label: {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pick from iPhone Contacts")
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func personChip(id: String, name: String, isCurrentUser: Bool) -> some View {
        let selected = participants.contains(where: { $0.id == id })
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            togglePerson(id: id, name: name, isCurrentUser: isCurrentUser)
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(selected ? Color.fuelInk : Color.primary.opacity(0.12))
                    .frame(width: 24, height: 24)
                    .overlay(
                        Image(systemName: selected ? "checkmark" : "person.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(selected ? Color.fuelYellow : .secondary)
                    )
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? Color.fuelInk : .primary)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .background(selected ? Color.fuelYellow : Color.primary.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 3. Smart Carpool Adjustments Strip (Driver Perk, Rounding, Wear & Tear)

    private var quickAdjustmentsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Driver Discount cycle
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let all = DriverSplitPerk.allCases
                    let idx = all.firstIndex(of: driverPerk) ?? 0
                    driverPerk = all[(idx + 1) % all.count]
                } label: {
                    Label(driverPerk == .none ? "Driver Perk" : driverPerk.rawValue, systemImage: "steeringwheel")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(driverPerk == .none ? .primary : Color.fuelInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(driverPerk == .none ? cardBackground : Color.fuelYellow, in: Capsule())
                        .overlay(Capsule().strokeBorder(cardBorder, lineWidth: driverPerk == .none ? 1 : 0))
                }
                .buttonStyle(.plain)

                // Rounding cycle
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let all = SplitRoundingMode.allCases
                    let idx = all.firstIndex(of: roundingMode) ?? 0
                    roundingMode = all[(idx + 1) % all.count]
                } label: {
                    Label(roundingMode == .exact ? "Round Up" : roundingMode.rawValue, systemImage: "arrow.up.to.line.compact")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(roundingMode == .exact ? .primary : Color.fuelInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(roundingMode == .exact ? cardBackground : Color.fuelYellow, in: Capsule())
                        .overlay(Capsule().strokeBorder(cardBorder, lineWidth: roundingMode == .exact ? 1 : 0))
                }
                .buttonStyle(.plain)

                // Wear & Tear buffer (0 / +5c / +10c / +15c per km)
                if (distanceKM ?? 0) > 0.5 {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        let steps: [Double] = [0, 5, 10, 15]
                        let idx = steps.firstIndex(of: wearRateCentsPerKM) ?? 0
                        wearRateCentsPerKM = steps[(idx + 1) % steps.count]
                    } label: {
                        Label(wearRateCentsPerKM > 0 ? "Wear +\(Int(wearRateCentsPerKM))c/km" : "Wear & Tear", systemImage: "wrench.and.screwdriver.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(wearRateCentsPerKM > 0 ? Color.fuelInk : .primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(wearRateCentsPerKM > 0 ? Color.fuelYellow : cardBackground, in: Capsule())
                            .overlay(Capsule().strokeBorder(cardBorder, lineWidth: wearRateCentsPerKM > 0 ? 0 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 4. Itemised Extras Card (Tolls, Parking, Snacks, Car Wash, Ferry)

    private var itemisedExtrasCard: some View {
        let presets = ["Tolls", "Parking", "Snacks", "Coffee", "Car Wash", "Ferry"]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Extras & Tolls")
                    .font(.subheadline.weight(.bold))
                Spacer()
                if extrasTotalAUD > 0 {
                    Text("+\(FuelFormat.money(extrasTotalAUD))")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { label in
                        Button {
                            newExtraTitle = label
                        } label: {
                            Text(label)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(newExtraTitle == label ? Color.fuelInk : .primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(newExtraTitle == label ? Color.fuelYellow : Color.primary.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("Item (e.g. CityLink Toll)", text: $newExtraTitle)
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                TextField("$0.00", text: $newExtraAmount)
                    .keyboardType(.decimalPad)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .frame(width: 72)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button {
                    let amt = Double(newExtraAmount.replacingOccurrences(of: ",", with: ".")) ?? 0
                    guard amt > 0 else { return }
                    let label = newExtraTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    extraItems.append(SplitExtraItem(title: label.isEmpty ? "Extra" : label, amountAUD: amt))
                    newExtraTitle = ""
                    newExtraAmount = ""
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(width: 34, height: 34)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if !extraItems.isEmpty {
                VStack(spacing: 6) {
                    ForEach(extraItems) { item in
                        HStack {
                            Text(item.title)
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(FuelFormat.money(item.amountAUD))
                                .font(.caption.weight(.bold).monospacedDigit())
                            Button {
                                extraItems.removeAll { $0.id == item.id }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: 5. Split Mode Picker (5 Modes including By km)

    private var splitModeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SplitMode.allCases) { m in
                        let selected = mode == m
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                                switchMode(to: m)
                            }
                        } label: {
                            Text(m.rawValue)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(selected ? Color.fuelInk : .primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background {
                                    if selected {
                                        Capsule()
                                            .fill(Color.fuelYellow)
                                            .matchedGeometryEffect(id: "splitModePill", in: modePillNS)
                                    } else {
                                        Capsule().fill(Color.primary.opacity(0.07))
                                    }
                                }
                        }
                        .buttonStyle(SplitPressButtonStyle())
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: validationStatus.isValid ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(validationStatus.isValid ? accentGreen : .orange)
                Text(validationStatus.message)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(validationStatus.isValid ? accentGreen : .orange)
                Spacer()
                if !validationStatus.isValid && (mode == .exact || mode == .percentage), !participants.isEmpty {
                    Button("Auto-balance") {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.24)) {
                            autoBalanceRemaining()
                        }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.fuelYellow, in: Capsule())
                    .buttonStyle(SplitPressButtonStyle())
                }
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: 6. Everyone Pays Breakdown Card (With Quick-Swap Payer Menu)

    private var everyonePaysCard: some View {
        let computed = computedParticipants
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Everyone pays")
                    .font(.headline)
                Spacer()
                Text("Tap a name for options")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if computed.isEmpty {
                Text("Tap someone above to start splitting this drive.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(computed.enumerated()), id: \.element.id) { idx, person in
                        let isPayer = person.id == paidByID
                        HStack(spacing: 10) {
                            Menu {
                                Button {
                                    paidByID = person.id
                                    showToast("\(person.name) set as payer")
                                } label: {
                                    Label("Set \(person.name) as Payer", systemImage: "creditcard.fill")
                                }
                                if participants.count > 1 {
                                    Button(role: .destructive) {
                                        togglePerson(id: person.id, name: person.name, isCurrentUser: person.isCurrentUser)
                                    } label: {
                                        Label("Remove from Split", systemImage: "person.badge.minus")
                                    }
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(splitSegmentColor(at: idx))
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Text(String(person.name.prefix(1)).uppercased())
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(Color.fuelInk)
                                        )

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text(person.name)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(.primary)
                                            if isPayer {
                                                Text("PAID")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(Color.fuelInk)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 2)
                                                    .background(Color.fuelYellow, in: Capsule())
                                            }
                                        }
                                        Text(modeSubtitle(for: person))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            Spacer()

                            if mode == .exact {
                                HStack(spacing: 3) {
                                    Text("$").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                    TextField("0.00", text: liveCustomStringBinding(for: person.id, digits: 2))
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.trailing)
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .frame(width: 68)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            } else if mode == .percentage {
                                HStack(spacing: 6) {
                                    TextField("0", text: liveCustomStringBinding(for: person.id, digits: 0))
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.trailing)
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .frame(width: 48)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 5)
                                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Text("%").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                                    Text(FuelFormat.money(person.amountAUD))
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .contentTransition(.numericText())
                                        .frame(minWidth: 56, alignment: .trailing)
                                }
                            } else if mode == .byKM {
                                HStack(spacing: 5) {
                                    TextField("km", text: liveCustomStringBinding(for: person.id, digits: 1))
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.trailing)
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .frame(width: 52)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 5)
                                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    Text("km").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                                    Text(FuelFormat.money(person.amountAUD))
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .contentTransition(.numericText())
                                        .frame(minWidth: 54, alignment: .trailing)
                                }
                            } else if mode == .shares {
                                HStack(spacing: 6) {
                                    Button { adjustShare(for: person.id, delta: -0.5) } label: {
                                        Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(.secondary)
                                    }.buttonStyle(.plain)

                                    Text(String(format: "%.1f×", max(0, person.customValue)))
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .frame(minWidth: 34)

                                    Button { adjustShare(for: person.id, delta: 0.5) } label: {
                                        Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelInk)
                                    }.buttonStyle(.plain)

                                    Text(FuelFormat.money(person.amountAUD))
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .frame(minWidth: 56, alignment: .trailing)
                                }
                            } else {
                                Text(FuelFormat.money(person.amountAUD))
                                    .font(.fuelReading(.headline, weight: .bold))
                                    .foregroundStyle(.primary)
                                    .contentTransition(.numericText())
                            }
                        }
                        .padding(.vertical, 9)

                        if idx < computed.count - 1 { Divider() }
                    }
                }
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: 7. Settlement Summary

    @ViewBuilder
    private var owesSummaryCard: some View {
        let debtors = computedParticipants.filter { $0.id != paidByID && $0.amountAUD > 0.005 }
        if !debtors.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Settlement summary")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                ForEach(debtors) { debtor in
                    HStack {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.caption)
                            .foregroundStyle(accentGreen)
                        Text("\(debtor.name) owes \(payerName)")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(FuelFormat.money(debtor.amountAUD))
                            .font(.fuelReading(.subheadline, weight: .bold))
                            .foregroundStyle(accentGreen)
                    }
                }
            }
            .padding(14)
            .background(accentGreen.opacity(colorScheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(accentGreen.opacity(0.28), lineWidth: 1))
        }
    }

    // MARK: 8. Category, PayID, Post to Socials & Notes

    private var optionsAndNotesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Category tags
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SplitCategory.allCases) { cat in
                        let selected = category == cat
                        Button {
                            category = cat
                        } label: {
                            Label(cat.rawValue, systemImage: cat.symbol)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(selected ? Color.fuelInk : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? Color.fuelYellow : Color.primary.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            HStack {
                Toggle(isOn: $includePayID) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include my PayID / BSB")
                            .font(.subheadline.weight(.semibold))
                        Text(social.payIDProfile.formattedLine ?? "Tap Setup to add your PayID once")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(Color.fuelYellow)

                Button(social.payIDProfile.hasDetails ? "Edit" : "Setup") {
                    showPayIDSetup = true
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
            }

            Divider()

            TextField("Note (e.g. Weekend trip to Torquay)...", text: $notesText)
                .font(.subheadline)
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: Bottom Action Bar (Copy / Share Card / Save Split)

    private var bottomActionBar: some View {
        let cardImg = SharedSplitCardImage(split: previewSplit, payIDProfile: social.payIDProfile)
        return HStack(spacing: 8) {
            Button {
                UIPasteboard.general.string = previewSplit.shareSummaryText(payIDProfile: social.payIDProfile)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showToast("Copied breakdown to clipboard")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 50)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!validationStatus.isValid)

            ShareLink(item: cardImg, preview: SharePreview("FuelTrax Split", image: cardImg)) {
                Image(systemName: "square.and.arrow.up")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 50)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!validationStatus.isValid)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                let saved = previewSplit
                social.saveSplit(saved)
                if postToSocials {
                    social.postSplitToSocials(saved)
                }
                dismiss()
            } label: {
                Text(existingSplit == nil ? "Save Split" : "Update Split")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!validationStatus.isValid)
            .opacity(validationStatus.isValid ? 1 : 0.45)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial)
    }

    // MARK: Helpers

    private func modeSubtitle(for person: SplitParticipant) -> String {
        switch mode {
        case .equal:
            if person.id == "me" && driverPerk != .none && participants.count > 1 {
                return driverPerk.rawValue
            }
            let pct = participants.isEmpty ? 0 : (100.0 / Double(participants.count))
            return String(format: "%.0f%% equal share", pct)
        case .exact: return "Exact amount"
        case .percentage: return String(format: "%.0f%% of %@", max(0, person.customValue), FuelFormat.money(totalBill))
        case .shares: return String(format: "%.1f shares", max(0, person.customValue))
        case .byKM: return String(format: "%.1f km ridden", max(0, person.customValue))
        }
    }

    private func togglePerson(id: String, name: String, isCurrentUser: Bool) {
        if let idx = participants.firstIndex(where: { $0.id == id }) {
            guard participants.count > 1 else { return }
            participants.remove(at: idx)
            if paidByID == id, let first = participants.first { paidByID = first.id }
        } else {
            let defaultVal: Double
            switch mode {
            case .equal, .shares: defaultVal = 1
            case .byKM: defaultVal = max(1, effectiveKM > 0 ? effectiveKM : 10)
            case .exact, .percentage: defaultVal = 0
            }
            participants.append(SplitParticipant(id: id, name: name, isCurrentUser: isCurrentUser, amountAUD: 0, customValue: defaultVal))
        }
        if mode == .percentage { rebalancePercentages() }
    }

    private func addParticipantByName(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if participants.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            showToast("\(trimmed) is already added")
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let guestID = "guest-\(UUID().uuidString.prefix(8))"
        let val: Double = mode == .byKM ? max(1, effectiveKM > 0 ? effectiveKM : 10) : (mode == .shares ? 1 : 0)
        participants.append(SplitParticipant(id: guestID, name: trimmed, isCurrentUser: false, amountAUD: 0, customValue: val))
        if mode == .percentage { rebalancePercentages() }
    }

    private func applyCrew(_ crew: SplitCrew) {
        var next: [SplitParticipant] = [
            SplitParticipant(id: "me", name: "You", isCurrentUser: true, amountAUD: 0, customValue: 1, isSettled: true)
        ]
        for m in crew.members where m.id != "me" {
            next.append(SplitParticipant(id: m.id, name: m.name, isCurrentUser: false, amountAUD: 0, customValue: 1))
        }
        participants = next
        paidByID = "me"
        if mode == .percentage { rebalancePercentages() }
        showToast("Applied \(crew.name)")
    }

    private func liveCustomStringBinding(for id: String, digits: Int) -> Binding<String> {
        Binding(
            get: {
                if let cached = customInputStrings[id] { return cached }
                let val = participants.first(where: { $0.id == id })?.customValue ?? 0
                if val == 0 { return "" }
                return digits == 0 ? String(format: "%.0f", val) : String(format: "%.\(digits)f", val)
            },
            set: { text in
                customInputStrings[id] = text
                let parsed = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
                if let idx = participants.firstIndex(where: { $0.id == id }) {
                    participants[idx].customValue = max(0, parsed)
                }
            }
        )
    }

    private func autoBalanceRemaining() {
        guard !participants.isEmpty else { return }
        customInputStrings.removeAll()
        if mode == .exact {
            let lastIdx = participants.count - 1
            let sumOthers = participants.prefix(lastIdx).reduce(0.0) { $0 + max(0, $1.customValue) }
            let remaining = max(0, totalBill - sumOthers)
            participants[lastIdx].customValue = (remaining * 100.0).rounded() / 100.0
            showToast("Balanced \(participants[lastIdx].name) to \(FuelFormat.money(participants[lastIdx].customValue))")
        } else if mode == .percentage {
            let lastIdx = participants.count - 1
            let sumOthers = participants.prefix(lastIdx).reduce(0.0) { $0 + max(0, $1.customValue) }
            participants[lastIdx].customValue = max(0, (100.0 - sumOthers).rounded())
            showToast("Balanced percentages to 100%")
        }
    }

    private func switchMode(to newMode: SplitMode) {
        let currentComputed = computedParticipants
        customInputStrings.removeAll()
        mode = newMode
        switch newMode {
        case .equal, .shares:
            for i in participants.indices { participants[i].customValue = 1 }
        case .exact:
            for i in participants.indices { participants[i].customValue = currentComputed[i].amountAUD }
        case .percentage:
            rebalancePercentages()
        case .byKM:
            let baseKM = effectiveKM > 0 ? (effectiveKM * 10).rounded() / 10 : 20.0
            for i in participants.indices { participants[i].customValue = baseKM }
        }
    }

    private func rebalancePercentages() {
        guard !participants.isEmpty else { return }
        let base = (100.0 / Double(participants.count)).rounded()
        var assigned = 0.0
        for i in participants.indices {
            if i == participants.count - 1 {
                participants[i].customValue = max(0, 100.0 - assigned)
            } else {
                participants[i].customValue = base
                assigned += base
            }
        }
    }

    private func customValueBinding(for id: String) -> Binding<Double> {
        Binding(
            get: { participants.first(where: { $0.id == id })?.customValue ?? 0 },
            set: { newVal in
                if let idx = participants.firstIndex(where: { $0.id == id }) {
                    participants[idx].customValue = max(0, newVal)
                }
            }
        )
    }

    private func adjustShare(for id: String, delta: Double) {
        guard let idx = participants.firstIndex(where: { $0.id == id }) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        participants[idx].customValue = max(0, participants[idx].customValue + delta)
    }

    private func showToast(_ text: String) {
        withAnimation(.snappy(duration: 0.2)) { toastText = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            await MainActor.run {
                if toastText == text {
                    withAnimation { toastText = nil }
                }
            }
        }
    }
}

// MARK: - Record Partial Payment Sheet

private struct RecordPaymentSheet: View {
    let split: TripSplit
    let participant: SplitParticipant
    let onRecord: (Double, SplitPaymentMethod) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var amountText: String
    @State private var method: SplitPaymentMethod = .payID

    init(split: TripSplit, participant: SplitParticipant, onRecord: @escaping (Double, SplitPaymentMethod) -> Void) {
        self.split = split
        self.participant = participant
        self.onRecord = onRecord
        _amountText = State(initialValue: String(format: "%.2f", participant.remainingAUD))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Payment from \(participant.name)") {
                    HStack {
                        Text("$")
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.headline.monospacedDigit())
                    }
                    LabeledContent("Remaining owed", value: FuelFormat.money(participant.remainingAUD))
                }
                Section("Payment method") {
                    Picker("Method", selection: $method) {
                        ForEach(SplitPaymentMethod.allCases) { m in
                            Label(m.rawValue, systemImage: m.symbol).tag(m)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("Record Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        if amt > 0 {
                            onRecord(amt, method)
                            dismiss()
                        }
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - PayID & Bank Setup Sheet

struct PayIDSetupSheet: View {
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var payID: String
    @State private var bsb: String
    @State private var accountNumber: String
    @State private var accountName: String
    @State private var autoInclude: Bool

    init() {
        let p = SocialStore.shared.payIDProfile
        _payID = State(initialValue: p.payID)
        _bsb = State(initialValue: p.bsb)
        _accountNumber = State(initialValue: p.accountNumber)
        _accountName = State(initialValue: p.accountName)
        _autoInclude = State(initialValue: p.autoInclude)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("PayID (Phone or Email)") {
                    TextField("e.g. 0412 345 678", text: $payID)
                }
                Section("Bank Transfer (Optional)") {
                    TextField("BSB (e.g. 063-000)", text: $bsb)
                    TextField("Account Number", text: $accountNumber)
                    TextField("Account Name", text: $accountName)
                }
                Section {
                    Toggle("Auto-include in shared splits & reminders", isOn: $autoInclude)
                        .tint(Color.fuelYellow)
                }
            }
            .navigationTitle("Payment Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        social.updatePayIDProfile(SplitPayIDProfile(
                            payID: payID, bsb: bsb, accountNumber: accountNumber,
                            accountName: accountName, autoInclude: autoInclude
                        ))
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Splitwise-Style Balances & Splits Hub (Pro)

private enum SplitHistoryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case open = "Open"
    case settled = "Settled"
    case youPaid = "You Paid"
    case youOwe = "You Owe"
    var id: String { rawValue }
}

struct SplitBalancesSheet: View {
    @ObservedObject private var social = SocialStore.shared
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var editingSplit: TripSplit?
    @State private var selectedPerson: PersonSplitBalance?
    @State private var showCombineDrives = false
    @State private var showPayIDSetup = false
    @State private var search = ""
    @State private var filter: SplitHistoryFilter = .all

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

    private var filteredSplits: [TripSplit] {
        social.splits.filter { split in
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .open: matchesFilter = !split.isAllSettled
            case .settled: matchesFilter = split.isAllSettled
            case .youPaid: matchesFilter = split.paidByID == "me"
            case .youOwe: matchesFilter = split.paidByID != "me" && split.unsettledIOwe > 0.005
            }
            let matchesSearch: Bool
            if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                matchesSearch = true
            } else {
                let names = split.participants.map(\.name).joined(separator: " ")
                matchesSearch = (split.title + " " + split.category.rawValue + " " + names)
                    .localizedCaseInsensitiveContains(search)
            }
            return matchesFilter && matchesSearch
        }
    }

    var body: some View {
        let balances = social.personBalances()
        let transfers = social.simplifiedTransfers()
        let owedToMe = social.totalOwedToMe
        let iOwe = social.totalIOwe
        let savedMonth = social.totalSavedBySplitting(thisMonthOnly: true)
        let savedAll = social.totalSavedBySplitting(thisMonthOnly: false)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        balanceTile(title: "OWED TO YOU", amount: owedToMe, color: accentGreen)
                        balanceTile(title: "YOU OWE", amount: iOwe, color: iOwe > 0 ? .orange : .secondary)
                        balanceTile(title: "SAVED", amount: savedAll, color: colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                    }

                    if savedAll > 0.01 {
                        savingsBanner(savedMonth: savedMonth, savedAll: savedAll)
                    }

                    quickToolsBar

                    if transfers.count >= 2 {
                        simplifiedDebtsCard(transfers: transfers)
                    }

                    balancesCard(balances: balances)
                    splitHistoryCard
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Splits & Balances")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $editingSplit) { split in
                TripSplitSheet(
                    tripID: split.tripID,
                    linkedTripIDs: split.linkedTripIDs,
                    defaultTitle: split.title,
                    defaultFuelCost: split.fuelCostAUD,
                    distanceKM: split.distanceKM,
                    existingSplit: split
                )
            }
            .sheet(item: $selectedPerson) { person in
                PersonSplitLedgerSheet(person: person)
            }
            .sheet(isPresented: $showCombineDrives) {
                CombineDrivesSplitSheet()
            }
            .sheet(isPresented: $showPayIDSetup) {
                PayIDSetupSheet()
            }
        }
    }

    private func savingsBanner(savedMonth: Double, savedAll: Double) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.fuelInk)
                .frame(width: 32, height: 32)
                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("You saved \(FuelFormat.money(savedMonth)) this month")
                    .font(.subheadline.weight(.bold))
                Text("\(FuelFormat.money(savedAll)) saved all-time across \(social.splits.count) split \(social.splits.count == 1 ? "drive" : "drives")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(12)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.35), lineWidth: 1))
    }

    private var quickToolsBar: some View {
        HStack(spacing: 8) {
            Button { showCombineDrives = true } label: {
                Label("Combine", systemImage: "square.stack.3d.up.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)

            Button { showPayIDSetup = true } label: {
                Label("PayID", systemImage: "creditcard.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)

            ShareLink(
                item: SplitCSVExport(text: social.exportSplitsCSV()),
                preview: SharePreview("FuelTrax Splits.csv")
            ) {
                Label("CSV", systemImage: "tablecells")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func simplifiedDebtsCard(transfers: [SimplifiedTransfer]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Simplified Debts", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(transfers.count) transfers")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(transfers) { t in
                HStack(spacing: 8) {
                    Text("\(t.fromName) → \(t.toName)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(FuelFormat.money(t.amountAUD))
                        .font(.fuelReading(.caption, weight: .bold))
                        .foregroundStyle(accentGreen)
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.snappy(duration: 0.24)) {
                            social.settleTransfer(t)
                        }
                    } label: {
                        Text("Settle")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.fuelYellow, in: Capsule())
                    }
                    .buttonStyle(SplitPressButtonStyle())
                }
            }
        }
        .padding(14)
        .background(accentGreen.opacity(colorScheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(accentGreen.opacity(0.28), lineWidth: 1))
    }

    private func balancesCard(balances: [PersonSplitBalance]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Balances")
                .font(.headline)

            if balances.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(accentGreen)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All settled up!")
                            .font(.subheadline.weight(.bold))
                        Text("No unsettled fuel splits with anyone right now.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(balances.enumerated()), id: \.element.id) { idx, person in
                        balanceRow(person: person)
                        if idx < balances.count - 1 { Divider() }
                    }
                }
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func balanceRow(person: PersonSplitBalance) -> some View {
        let payLine = social.payIDProfile.formattedLine.map { " \($0)" } ?? ""
        let reminder = "Hey \(person.name), quick FuelTrax fuel split reminder: \(FuelFormat.money(abs(person.netAUD))) for our recent drive\(person.unsettledCount > 1 ? "s" : "").\(payLine)"
        return HStack(spacing: 10) {
            Button {
                selectedPerson = person
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color.fuelYellow)
                        .frame(width: 36, height: 36)
                        .overlay(
                            Text(String(person.name.prefix(1)).uppercased())
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(person.netAUD >= 0
                             ? "owes you \(FuelFormat.money(person.netAUD))"
                             : "you owe \(FuelFormat.money(abs(person.netAUD)))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(person.netAUD >= 0 ? accentGreen : .orange)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            ShareLink(item: reminder) {
                Image(systemName: "paperplane.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(width: 32, height: 30)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.snappy(duration: 0.22)) {
                    social.settlePerson(personID: person.id)
                }
            } label: {
                Text("Settle up")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color.fuelYellow, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 9)
    }

    private var splitHistoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Split drives")
                .font(.headline)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search drives or people...", text: $search)
                    .font(.subheadline)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SplitHistoryFilter.allCases) { f in
                        let active = filter == f
                        Button {
                            filter = f
                        } label: {
                            Text(f.rawValue)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(active ? Color.fuelInk : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? Color.fuelYellow : Color.primary.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if filteredSplits.isEmpty {
                Text(social.splits.isEmpty
                     ? "Finish a drive and tap Split on the receipt to divide fuel costs with passengers."
                     : "No splits match this filter.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredSplits.enumerated()), id: \.element.id) { idx, split in
                        Button {
                            editingSplit = split
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: split.category.symbol)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.fuelInk)
                                    .frame(width: 28, height: 28)
                                    .background(Color.fuelYellow.opacity(0.85), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(split.title)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(split.date.formatted(date: .abbreviated, time: .shortened)) · \(split.participants.count) people · \(split.mode.rawValue)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(FuelFormat.money(split.totalAUD))
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .foregroundStyle(.primary)
                                    Text(split.isAllSettled ? "Settled" : "\(split.openCount) open")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(split.isAllSettled ? accentGreen : .orange)
                                }
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < filteredSplits.count - 1 { Divider() }
                    }
                }
            }
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func balanceTile(title: String, amount: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            Text(FuelFormat.money(abs(amount)))
                .font(.fuelReading(.subheadline, weight: .bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }
}

// MARK: - Per-Person Split Ledger Sheet

private struct PersonSplitLedgerSheet: View {
    let person: PersonSplitBalance
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let items = social.splitsInvolving(personID: person.id)
        let totalShared = items.reduce(0.0) { $0 + $1.totalAUD }
        NavigationStack {
            List {
                Section {
                    LabeledContent("Current balance", value: person.netAUD >= 0
                                   ? "Owes you \(FuelFormat.money(person.netAUD))"
                                   : "You owe \(FuelFormat.money(abs(person.netAUD)))")
                    LabeledContent("Shared drives", value: "\(items.count)")
                    LabeledContent("Total fuel split together", value: FuelFormat.money(totalShared))
                }
                Section("Drive history") {
                    ForEach(items) { split in
                        let share = split.participants.first(where: { $0.id == person.id })
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(split.title).font(.subheadline.weight(.semibold))
                                Text(split.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let share {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(FuelFormat.money(share.amountAUD))
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                    Text(share.isSettled ? "Settled" : "Open")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(share.isSettled ? .green : .orange)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(person.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

// MARK: - Multi-Trip Combine Drives Split Sheet

private struct CombineDrivesSplitSheet: View {
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTripIDs: Set<UUID> = []
    @State private var showSplitComposer = false

    private var selectedTrips: [Trip] {
        store.trips.filter { selectedTripIDs.contains($0.id) }
    }

    private var combinedCost: Double {
        selectedTrips.compactMap(\.cost).reduce(0, +)
    }

    private var combinedKM: Double {
        selectedTrips.compactMap(\.km).reduce(0, +)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Select drives to bundle into one bill") {
                    ForEach(Array(store.trips.prefix(25))) { trip in
                        let picked = selectedTripIDs.contains(trip.id)
                        Button {
                            if picked { selectedTripIDs.remove(trip.id) } else { selectedTripIDs.insert(trip.id) }
                        } label: {
                            HStack {
                                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(picked ? Color.fuelYellow : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(trip.tag.isEmpty ? (store.vehicle(trip.vehicleID)?.name ?? "Drive") : trip.tag)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(trip.start.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(trip.cost.map(FuelFormat.money) ?? "—")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Combine Drives")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Split (\(selectedTripIDs.count))") {
                        showSplitComposer = true
                    }
                    .fontWeight(.bold)
                    .disabled(selectedTripIDs.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !selectedTripIDs.isEmpty {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(selectedTripIDs.count) \(selectedTripIDs.count == 1 ? "drive" : "drives") · \(FuelFormat.number(combinedKM)) km")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(FuelFormat.money(combinedCost))
                                .font(.fuelReading(.headline, weight: .bold))
                                .contentTransition(.numericText())
                        }
                        Spacer()
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            showSplitComposer = true
                        } label: {
                            Text("Split Combined")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Color.fuelYellow, in: Capsule())
                        }
                        .buttonStyle(SplitPressButtonStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.24), value: selectedTripIDs.count)
            .sheet(isPresented: $showSplitComposer, onDismiss: { dismiss() }) {
                TripSplitSheet(
                    tripID: selectedTrips.first?.id,
                    linkedTripIDs: Array(selectedTripIDs),
                    defaultTitle: "Road Trip (\(selectedTripIDs.count) drives)",
                    defaultFuelCost: combinedCost,
                    distanceKM: combinedKM
                )
            }
        }
    }
}

// MARK: - Dedicated Splits Tab (Replaces Socials Tab in History Hub)

struct SplitsTabView: View {
    @ObservedObject private var social = SocialStore.shared
    @EnvironmentObject private var store: GarageStore
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var filterPillNS

    @State private var showDrivePicker = false
    @State private var showCombineDrives = false
    @State private var showPayIDSetup = false
    @State private var showCustomSplit = false
    @State private var quickSplitTrip: Trip?
    @State private var crewToSplit: SplitCrew?
    @State private var editingSplit: TripSplit?
    @State private var selectedPerson: PersonSplitBalance?
    @State private var search = ""
    @State private var filter: SplitHistoryFilter = .all
    @State private var toastText: String?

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

    private var unsplitRecentTrips: [Trip] {
        Array(
            store.trips
                .filter { ($0.cost ?? 0) > 0.05 && social.split(for: $0.id) == nil }
                .prefix(5)
        )
    }

    private var filteredSplits: [TripSplit] {
        social.splits.filter { split in
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .open: matchesFilter = !split.isAllSettled
            case .settled: matchesFilter = split.isAllSettled
            case .youPaid: matchesFilter = split.paidByID == "me"
            case .youOwe: matchesFilter = split.paidByID != "me" && split.unsettledIOwe > 0.005
            }
            let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return matchesFilter }
            let names = split.participants.map(\.name).joined(separator: " ")
            let matchesSearch = (split.title + " " + split.category.rawValue + " " + names)
                .localizedCaseInsensitiveContains(q)
            return matchesFilter && matchesSearch
        }
    }

    var body: some View {
        let balances = social.personBalances()
        let transfers = social.simplifiedTransfers()

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heroBalanceCard

                if !unsplitRecentTrips.isEmpty {
                    quickSplitRecentStrip
                }

                if transfers.count >= 2 {
                    simplifiedDebtsSection(transfers: transfers)
                }

                peopleBalancesSection(balances: balances)

                if !social.savedCrews.isEmpty {
                    savedCrewsSection
                }

                splitHistorySection
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .top) {
            if let toastText {
                Text(toastText)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.fuelYellow, in: Capsule())
                    .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showDrivePicker) {
            SplitDrivePickerSheet(
                onPickTrip: { trip in quickSplitTrip = trip },
                onPickCustom: { showCustomSplit = true }
            )
        }
        .sheet(isPresented: $showCustomSplit) {
            TripSplitSheet(defaultTitle: "Fuel Split", defaultFuelCost: 0)
        }
        .sheet(item: $quickSplitTrip) { trip in
            TripSplitSheet(
                tripID: trip.id,
                defaultTitle: trip.tag.isEmpty ? (store.vehicle(trip.vehicleID)?.name ?? "Drive") : trip.tag,
                defaultFuelCost: trip.cost ?? 0,
                distanceKM: trip.km,
                existingSplit: social.split(for: trip.id)
            )
        }
        .sheet(item: $crewToSplit) { crew in
            let people = crew.members.map { (id: $0.id, name: $0.name) }
            let latestTrip = unsplitRecentTrips.first
            TripSplitSheet(
                tripID: latestTrip?.id,
                defaultTitle: crew.name,
                defaultFuelCost: latestTrip?.cost ?? 0,
                distanceKM: latestTrip?.km,
                preselectedPeople: people
            )
        }
        .sheet(item: $editingSplit) { split in
            TripSplitSheet(
                tripID: split.tripID,
                linkedTripIDs: split.linkedTripIDs,
                defaultTitle: split.title,
                defaultFuelCost: split.fuelCostAUD,
                distanceKM: split.distanceKM,
                existingSplit: split
            )
        }
        .sheet(item: $selectedPerson) { person in
            PersonSplitLedgerSheet(person: person)
        }
        .sheet(isPresented: $showCombineDrives) {
            CombineDrivesSplitSheet()
        }
        .sheet(isPresented: $showPayIDSetup) {
            PayIDSetupSheet()
        }
    }

    // MARK: 1. Dark Precision Instrument Hero Balance Card

    private var heroBalanceCard: some View {
        let owedToMe = social.totalOwedToMe
        let iOwe = social.totalIOwe
        let net = owedToMe - iOwe
        let savedAll = social.totalSavedBySplitting(thisMonthOnly: false)
        let netPrefix = net > 0.005 ? "+" : (net < -0.005 ? "-" : "")
        let netColor: Color = net > 0.005 ? accentGreen : (net < -0.005 ? .orange : .white)
        let netSubtitle: String = {
            if net > 0.005 { return "Overall owed to you" }
            if net < -0.005 { return "Overall you owe" }
            return social.splits.isEmpty ? "Split a drive to track balances" : "All settled up"
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.fuelYellow)
                        .frame(width: 7, height: 7)
                    Text("FUEL SPLITS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Color.fuelYellow)
                }
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showPayIDSetup = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: social.payIDProfile.hasDetails ? "checkmark.circle.fill" : "creditcard.fill")
                            .font(.caption2.weight(.bold))
                        Text(social.payIDProfile.hasDetails ? "PayID Ready" : "Add PayID")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(social.payIDProfile.hasDetails ? accentGreen : Color.fuelYellow)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.09), in: Capsule())
                }
                .buttonStyle(SplitPressButtonStyle())
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("\(netPrefix)\(FuelFormat.money(abs(net)))")
                    .font(.fuelReading(.largeTitle, weight: .bold))
                    .foregroundStyle(netColor)
                    .contentTransition(.numericText())
                Text(netSubtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }

            // 3-Column Inline Telemetry Strip
            HStack(spacing: 0) {
                heroMetric(label: "OWED TO YOU", value: FuelFormat.money(owedToMe), color: accentGreen)
                Spacer(minLength: 8)
                heroMetric(label: "YOU OWE", value: FuelFormat.money(iOwe), color: iOwe > 0.005 ? .orange : .white.opacity(0.55))
                Spacer(minLength: 8)
                heroMetric(label: "SAVED", value: FuelFormat.money(savedAll), color: Color.fuelYellow, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Primary Action Row: + Split a Drive | Combine
            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    showDrivePicker = true
                } label: {
                    Label("Split a Drive", systemImage: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(SplitPressButtonStyle())

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showCombineDrives = true
                } label: {
                    Label("Combine", systemImage: "square.stack.3d.up.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .background(Color.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(SplitPressButtonStyle())
            }
        }
        .padding(16)
        .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
    }

    private func heroMetric(label: String, value: String, color: Color, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.fuelReading(.subheadline, weight: .bold))
                .foregroundStyle(color)
                .contentTransition(.numericText())
        }
    }

    // MARK: 2. Quick-Split Recent Unsplit Drives Strip

    private var quickSplitRecentStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ready to split")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("Recent drives")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(unsplitRecentTrips) { trip in
                        let carName = store.vehicle(trip.vehicleID)?.name ?? "Drive"
                        let title = trip.tag.isEmpty ? carName : trip.tag
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            quickSplitTrip = trip
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(title)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text(trip.cost.map(FuelFormat.money) ?? "—")
                                        .font(.fuelReading(.caption, weight: .bold))
                                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                                }
                                HStack {
                                    Text(trip.km.map { "\(FuelFormat.number($0)) km" } ?? trip.start.formatted(date: .abbreviated, time: .omitted))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("Split ›")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.primary)
                                }
                            }
                            .padding(12)
                            .frame(width: 176, alignment: .leading)
                            .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(SplitPressButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: 3. Simplified Debts

    private func simplifiedDebtsSection(transfers: [SimplifiedTransfer]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Simplified Debts", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(transfers.count) transfers")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(transfers) { t in
                HStack(spacing: 8) {
                    Text("\(t.fromName) → \(t.toName)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(FuelFormat.money(t.amountAUD))
                        .font(.fuelReading(.caption, weight: .bold))
                        .foregroundStyle(accentGreen)
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.snappy(duration: 0.24)) {
                            social.settleTransfer(t)
                        }
                        showToast("Settled \(t.fromName) → \(t.toName)")
                    } label: {
                        Text("Settle")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.fuelYellow, in: Capsule())
                    }
                    .buttonStyle(SplitPressButtonStyle())
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accentGreen.opacity(colorScheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(accentGreen.opacity(0.28), lineWidth: 1))
    }

    // MARK: 4. People Balances

    private func peopleBalancesSection(balances: [PersonSplitBalance]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("People")
                .font(.headline)

            if balances.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(accentGreen)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Everyone is settled up")
                            .font(.subheadline.weight(.bold))
                        Text("When you split a drive, each person's balance appears here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(balances.enumerated()), id: \.element.id) { idx, person in
                        personBalanceRow(person: person)
                        if idx < balances.count - 1 { Divider() }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func personBalanceRow(person: PersonSplitBalance) -> some View {
        let payLine = social.payIDProfile.formattedLine.map { " \($0)" } ?? ""
        let reminder = "Hey \(person.name), quick FuelTrax fuel split reminder: \(FuelFormat.money(abs(person.netAUD))) for our recent drive\(person.unsettledCount > 1 ? "s" : "").\(payLine)"
        return HStack(spacing: 10) {
            Button {
                selectedPerson = person
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color.fuelYellow)
                        .frame(width: 36, height: 36)
                        .overlay(
                            Text(String(person.name.prefix(1)).uppercased())
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(person.netAUD >= 0
                             ? "owes you \(FuelFormat.money(person.netAUD))"
                             : "you owe \(FuelFormat.money(abs(person.netAUD)))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(person.netAUD >= 0 ? accentGreen : .orange)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            ShareLink(item: reminder) {
                Image(systemName: "paperplane.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(width: 32, height: 30)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            }
            .buttonStyle(SplitPressButtonStyle())

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.snappy(duration: 0.24)) {
                    social.settlePerson(personID: person.id)
                }
                showToast("Settled up with \(person.name)")
            } label: {
                Text("Settle")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.fuelYellow, in: Capsule())
            }
            .buttonStyle(SplitPressButtonStyle())
        }
        .padding(.vertical, 9)
    }

    // MARK: 5. Saved Crews Strip

    private var savedCrewsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved crews")
                .font(.subheadline.weight(.bold))
                .padding(.horizontal, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(social.savedCrews) { crew in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            crewToSplit = crew
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: crew.isDefaultCarpool ? "star.fill" : "person.3.fill")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelInk)
                                Text(crew.name)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("(\(crew.members.count + 1))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(cardBackground, in: Capsule())
                            .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(SplitPressButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: 6. All Split Drives Ledger

    private var splitHistorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Split history")
                    .font(.headline)
                Spacer()
                if !social.splits.isEmpty {
                    ShareLink(
                        item: SplitCSVExport(text: social.exportSplitsCSV()),
                        preview: SharePreview("FuelTrax Splits.csv")
                    ) {
                        Label("CSV", systemImage: "square.and.arrow.up")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Search drives or people...", text: $search)
                    .font(.subheadline)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SplitHistoryFilter.allCases) { f in
                        let active = filter == f
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                                filter = f
                            }
                        } label: {
                            Text(f.rawValue)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(active ? Color.fuelInk : .primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background {
                                    if active {
                                        Capsule()
                                            .fill(Color.fuelYellow)
                                            .matchedGeometryEffect(id: "splitsTabFilter", in: filterPillNS)
                                    } else {
                                        Capsule().fill(Color.primary.opacity(0.07))
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if filteredSplits.isEmpty {
                Text(social.splits.isEmpty
                     ? "Tap Split a Drive above to divide your first fuel bill."
                     : "No splits match this filter.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredSplits.enumerated()), id: \.element.id) { idx, split in
                        Button {
                            editingSplit = split
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: split.category.symbol)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.fuelInk)
                                    .frame(width: 30, height: 30)
                                    .background(Color.fuelYellow.opacity(0.9), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(split.title)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(split.date.formatted(date: .abbreviated, time: .shortened)) · \(split.participants.count) people · \(split.mode.rawValue)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(FuelFormat.money(split.totalAUD))
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .foregroundStyle(.primary)
                                    Text(split.isAllSettled ? "Settled" : "\(split.openCount) open")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(split.isAllSettled ? accentGreen : .orange)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < filteredSplits.count - 1 { Divider() }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func showToast(_ text: String) {
        withAnimation(.snappy(duration: 0.22)) { toastText = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            await MainActor.run {
                if toastText == text {
                    withAnimation { toastText = nil }
                }
            }
        }
    }
}

// MARK: - Pick a Recent Drive or Custom Bill to Split

private struct SplitDrivePickerSheet: View {
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dismiss) private var dismiss
    let onPickTrip: (Trip) -> Void
    let onPickCustom: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            onPickCustom()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.fuelYellow)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Custom Fuel Bill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("Enter any fuel or road trip amount manually")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if !store.trips.isEmpty {
                    Section("Pick a recent drive") {
                        ForEach(Array(store.trips.prefix(20))) { trip in
                            let carName = store.vehicle(trip.vehicleID)?.name ?? "Drive"
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                    onPickTrip(trip)
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(trip.tag.isEmpty ? carName : trip.tag)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text(trip.start.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(trip.cost.map(FuelFormat.money) ?? "—")
                                        .font(.fuelReading(.subheadline, weight: .bold))
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Split a Drive")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
