import Foundation
import SwiftUI

// MARK: - Firebase Configuration

public struct FirebaseConfig: Sendable {
    public let apiKey: String
    public let projectID: String

    public var isConfigured: Bool {
        !apiKey.isEmpty && !projectID.isEmpty && !apiKey.hasPrefix("YOUR_") && !projectID.hasPrefix("YOUR_")
    }

    public static func load() -> FirebaseConfig {
        if let url = Bundle.main.url(forResource: "FirebaseConfig", withExtension: "plist"),
           let data = try? Data(contentsOf: url),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            let key = (dict["FIREBASE_API_KEY"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let project = (dict["FIREBASE_PROJECT_ID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return FirebaseConfig(apiKey: key, projectID: project)
        }
        let info = Bundle.main.infoDictionary ?? [:]
        let key = (info["FIREBASE_API_KEY"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let project = (info["FIREBASE_PROJECT_ID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return FirebaseConfig(apiKey: key, projectID: project)
    }
}

// MARK: - Social & ShareDrive Models

public struct SocialAccount: Codable, Equatable, Sendable {
    public let uid: String
    public var email: String
    public var displayName: String
    public var handle: String
    public var joinedAt: Date
    public var idToken: String?
    public var refreshToken: String?
    public var isCloudBacked: Bool

    public init(uid: String, email: String, displayName: String, handle: String,
                joinedAt: Date = .now, idToken: String? = nil, refreshToken: String? = nil,
                isCloudBacked: Bool = false) {
        self.uid = uid
        self.email = email
        self.displayName = displayName
        self.handle = handle
        self.joinedAt = joinedAt
        self.idToken = idToken
        self.refreshToken = refreshToken
        self.isCloudBacked = isCloudBacked
    }
}

public struct SocialFriend: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var handle: String
    public var status: String
    public var joinedDaysAgo: Int
    public var isFollowing: Bool
    public var isBlocked: Bool
    public var avatarColorHex: String
    public var latestVehicle: String
    public var totalKm: Double

    public init(id: String, name: String, handle: String, status: String = "Parked",
                joinedDaysAgo: Int = 14, isFollowing: Bool = true, isBlocked: Bool = false,
                avatarColorHex: String = "#FFD138", latestVehicle: String = "Prado 250",
                totalKm: Double = 340) {
        self.id = id
        self.name = name
        self.handle = handle
        self.status = status
        self.joinedDaysAgo = joinedDaysAgo
        self.isFollowing = isFollowing
        self.isBlocked = isBlocked
        self.avatarColorHex = avatarColorHex
        self.latestVehicle = latestVehicle
        self.totalKm = totalKm
    }
}

public struct SocialCommentReply: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let authorID: String
    public let authorName: String
    public let text: String
    public let createdAt: Date
    public var likes: Int
    public var likedByMe: Bool

    public init(id: UUID = UUID(), authorID: String, authorName: String, text: String,
                createdAt: Date = .now, likes: Int = 0, likedByMe: Bool = false) {
        self.id = id
        self.authorID = authorID
        self.authorName = authorName
        self.text = text
        self.createdAt = createdAt
        self.likes = likes
        self.likedByMe = likedByMe
    }
}

public struct SocialComment: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let authorID: String
    public let authorName: String
    public var isFriend: Bool
    public let text: String
    public let createdAt: Date
    public var likes: Int
    public var likedByMe: Bool
    public var replies: [SocialCommentReply]

    public init(id: UUID = UUID(), authorID: String, authorName: String, isFriend: Bool = true,
                text: String, createdAt: Date = .now, likes: Int = 0, likedByMe: Bool = false,
                replies: [SocialCommentReply] = []) {
        self.id = id
        self.authorID = authorID
        self.authorName = authorName
        self.isFriend = isFriend
        self.text = text
        self.createdAt = createdAt
        self.likes = likes
        self.likedByMe = likedByMe
        self.replies = replies
    }
}

public enum SocialPostKind: String, Codable, Sendable {
    case sharedDrive
    case textPost
    case shareDriveRecap
}

public struct SocialPost: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let kind: SocialPostKind
    public let authorID: String
    public let authorName: String
    public var coAuthorName: String?
    public let title: String
    public var bodyText: String
    public let createdAt: Date
    public var distanceKM: Double?
    public var costAUD: Double?
    public var efficiencyLPer100: Double?
    public var vehicleName: String?
    public var comments: [SocialComment]

    public init(id: UUID = UUID(), kind: SocialPostKind, authorID: String, authorName: String,
                coAuthorName: String? = nil, title: String, bodyText: String = "",
                createdAt: Date = .now, distanceKM: Double? = nil, costAUD: Double? = nil,
                efficiencyLPer100: Double? = nil, vehicleName: String? = nil,
                comments: [SocialComment] = []) {
        self.id = id
        self.kind = kind
        self.authorID = authorID
        self.authorName = authorName
        self.coAuthorName = coAuthorName
        self.title = title
        self.bodyText = bodyText
        self.createdAt = createdAt
        self.distanceKM = distanceKM
        self.costAUD = costAUD
        self.efficiencyLPer100 = efficiencyLPer100
        self.vehicleName = vehicleName
        self.comments = comments
    }
}

public struct ShareDriveSession: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let code: String
    public let hostID: String
    public let hostName: String
    public let startedAt: Date
    public var participantIDs: [String]
    public var participantNames: [String]
    public var totalDistanceKM: Double
    public var estimatedFuelCostAUD: Double

    /// Maximum 4 other participants (5 people total including you).
    public static let maxOtherParticipants = 4

    public init(id: UUID = UUID(), code: String = ShareDriveSession.generateCode(),
                hostID: String, hostName: String, startedAt: Date = .now,
                participantIDs: [String] = [], participantNames: [String] = [],
                totalDistanceKM: Double = 0, estimatedFuelCostAUD: Double = 0) {
        self.id = id
        self.code = code
        self.hostID = hostID
        self.hostName = hostName
        self.startedAt = startedAt
        self.participantIDs = participantIDs
        self.participantNames = participantNames
        self.totalDistanceKM = totalDistanceKM
        self.estimatedFuelCostAUD = estimatedFuelCostAUD
    }

    public static func generateCode() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).compactMap { _ in chars.randomElement() })
    }

    public var inviteURLString: String {
        "fueltrax://sharedrive/join/\(code)"
    }
}

public struct ShareDriveInvite: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let code: String
    public let hostName: String
    public let createdAt: Date

    public init(id: UUID = UUID(), code: String, hostName: String, createdAt: Date = .now) {
        self.id = id
        self.code = code
        self.hostName = hostName
        self.createdAt = createdAt
    }
}

// MARK: - Fuel Split (Splitwise-Inspired Pro) Models

public enum SplitMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case equal = "Equal"
    case exact = "Exact $"
    case percentage = "Percent %"
    case shares = "Shares ×"
    case byKM = "By km"

    public var id: String { rawValue }
}

public enum SplitCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case carpool = "Carpool"
    case roadTrip = "Road Trip"
    case airport = "Airport Run"
    case errand = "Errand"
    case work = "Work"
    case weekend = "Weekend"

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .carpool: return "car.2.fill"
        case .roadTrip: return "map.fill"
        case .airport: return "airplane"
        case .errand: return "bag.fill"
        case .work: return "briefcase.fill"
        case .weekend: return "sun.max.fill"
        }
    }
}

public enum SplitPaymentMethod: String, CaseIterable, Identifiable, Codable, Sendable {
    case payID = "PayID"
    case bankTransfer = "Bank Transfer"
    case cash = "Cash"
    case osko = "Osko"
    case beem = "Beem"
    case appleCash = "Apple Cash"

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .payID: return "bolt.fill"
        case .bankTransfer: return "building.columns.fill"
        case .cash: return "banknote.fill"
        case .osko: return "arrow.left.arrow.right"
        case .beem: return "sparkles"
        case .appleCash: return "applelogo"
        }
    }
}

public enum SplitRoundingMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case exact = "Exact"
    case nearestDollar = "Round $1"
    case nearestFive = "Round $5"

    public var id: String { rawValue }

    public func apply(_ amount: Double) -> Double {
        guard amount > 0 else { return 0 }
        switch self {
        case .exact:
            return (amount * 100.0).rounded() / 100.0
        case .nearestDollar:
            return ceil(amount)
        case .nearestFive:
            return ceil(amount / 5.0) * 5.0
        }
    }
}

public enum DriverSplitPerk: String, CaseIterable, Identifiable, Codable, Sendable {
    case none = "Standard"
    case halfOff = "Driver 50%"
    case free = "Driver Free"

    public var id: String { rawValue }
}

public struct SplitExtraItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var amountAUD: Double

    public init(id: UUID = UUID(), title: String, amountAUD: Double) {
        self.id = id
        self.title = title
        self.amountAUD = amountAUD
    }
}

public struct SplitParticipant: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var isCurrentUser: Bool
    public var amountAUD: Double
    public var customValue: Double
    public var isSettled: Bool
    public var settledAt: Date?
    public var paidAmountAUD: Double
    public var paymentMethod: SplitPaymentMethod?

    public var remainingAUD: Double {
        if isSettled { return 0 }
        return max(0, amountAUD - paidAmountAUD)
    }

    public var paymentProgress: Double {
        guard amountAUD > 0.005 else { return isSettled ? 1 : 0 }
        if isSettled { return 1 }
        return min(1, max(0, paidAmountAUD / amountAUD))
    }

    public init(id: String, name: String, isCurrentUser: Bool = false,
                amountAUD: Double = 0, customValue: Double = 1,
                isSettled: Bool = false, settledAt: Date? = nil,
                paidAmountAUD: Double = 0, paymentMethod: SplitPaymentMethod? = nil) {
        self.id = id
        self.name = name
        self.isCurrentUser = isCurrentUser
        self.amountAUD = amountAUD
        self.customValue = customValue
        self.isSettled = isSettled
        self.settledAt = settledAt
        self.paidAmountAUD = paidAmountAUD
        self.paymentMethod = paymentMethod
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, isCurrentUser, amountAUD, customValue, isSettled, settledAt, paidAmountAUD, paymentMethod
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        isCurrentUser = try c.decodeIfPresent(Bool.self, forKey: .isCurrentUser) ?? false
        amountAUD = try c.decodeIfPresent(Double.self, forKey: .amountAUD) ?? 0
        customValue = try c.decodeIfPresent(Double.self, forKey: .customValue) ?? 1
        isSettled = try c.decodeIfPresent(Bool.self, forKey: .isSettled) ?? false
        settledAt = try c.decodeIfPresent(Date.self, forKey: .settledAt)
        paidAmountAUD = try c.decodeIfPresent(Double.self, forKey: .paidAmountAUD) ?? (isSettled ? amountAUD : 0)
        paymentMethod = try c.decodeIfPresent(SplitPaymentMethod.self, forKey: .paymentMethod)
    }
}

public struct SplitCrewMember: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct SplitCrew: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var members: [SplitCrewMember]
    public var isDefaultCarpool: Bool

    public init(id: UUID = UUID(), name: String, members: [SplitCrewMember], isDefaultCarpool: Bool = false) {
        self.id = id
        self.name = name
        self.members = members
        self.isDefaultCarpool = isDefaultCarpool
    }
}

public struct SplitPayIDProfile: Codable, Equatable, Sendable {
    public var payID: String
    public var bsb: String
    public var accountNumber: String
    public var accountName: String
    public var autoInclude: Bool

    public var hasDetails: Bool {
        !payID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        (!bsb.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !accountNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    public var formattedLine: String? {
        var parts: [String] = []
        let pid = payID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pid.isEmpty { parts.append("PayID: \(pid)") }
        let b = bsb.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = accountNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !b.isEmpty && !a.isEmpty { parts.append("BSB \(b) Acc \(a)") }
        let n = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty && !parts.isEmpty { parts.append("(\(n))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public init(payID: String = "", bsb: String = "", accountNumber: String = "", accountName: String = "", autoInclude: Bool = true) {
        self.payID = payID
        self.bsb = bsb
        self.accountNumber = accountNumber
        self.accountName = accountName
        self.autoInclude = autoInclude
    }
}

public struct SimplifiedTransfer: Identifiable, Equatable, Sendable {
    public var id: String { "\(fromID)->\(toID)" }
    public let fromID: String
    public let fromName: String
    public let toID: String
    public let toName: String
    public let amountAUD: Double

    public init(fromID: String, fromName: String, toID: String, toName: String, amountAUD: Double) {
        self.fromID = fromID
        self.fromName = fromName
        self.toID = toID
        self.toName = toName
        self.amountAUD = amountAUD
    }
}

public struct PendingShareDriveSplitPrompt: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let distanceKM: Double
    public let costAUD: Double
    public let participantIDs: [String]
    public let participantNames: [String]
    public let createdAt: Date

    public init(id: UUID = UUID(), title: String, distanceKM: Double, costAUD: Double,
                participantIDs: [String], participantNames: [String], createdAt: Date = .now) {
        self.id = id
        self.title = title
        self.distanceKM = distanceKM
        self.costAUD = costAUD
        self.participantIDs = participantIDs
        self.participantNames = participantNames
        self.createdAt = createdAt
    }
}

public struct TripSplit: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var tripID: UUID?
    public var linkedTripIDs: [UUID]
    public var title: String
    public var date: Date
    public var fuelCostAUD: Double
    public var extrasAUD: Double
    public var extraItems: [SplitExtraItem]
    public var distanceKM: Double?
    public var paidByID: String
    public var paidByName: String
    public var mode: SplitMode
    public var category: SplitCategory
    public var roundingMode: SplitRoundingMode
    public var driverPerk: DriverSplitPerk
    public var isReturnTrip: Bool
    public var wearRateCentsPerKM: Double
    public var includePayIDInShare: Bool
    public var participants: [SplitParticipant]
    public var notes: String

    public var effectiveFuelAUD: Double {
        let base = max(0, fuelCostAUD) * (isReturnTrip ? 2.0 : 1.0)
        let wear = max(0, wearRateCentsPerKM) / 100.0 * max(0, (distanceKM ?? 0) * (isReturnTrip ? 2.0 : 1.0))
        return base + wear
    }

    public var effectiveExtrasAUD: Double {
        if !extraItems.isEmpty {
            return extraItems.reduce(0) { $0 + max(0, $1.amountAUD) }
        }
        return max(0, extrasAUD)
    }

    public var totalAUD: Double {
        max(0, effectiveFuelAUD + effectiveExtrasAUD)
    }

    public init(id: UUID = UUID(), tripID: UUID? = nil, linkedTripIDs: [UUID] = [], title: String, date: Date = .now,
                fuelCostAUD: Double, extrasAUD: Double = 0, extraItems: [SplitExtraItem] = [], distanceKM: Double? = nil,
                paidByID: String = "me", paidByName: String = "You",
                mode: SplitMode = .equal, category: SplitCategory = .carpool,
                roundingMode: SplitRoundingMode = .exact, driverPerk: DriverSplitPerk = .none,
                isReturnTrip: Bool = false, wearRateCentsPerKM: Double = 0,
                includePayIDInShare: Bool = true, participants: [SplitParticipant] = [],
                notes: String = "") {
        self.id = id
        self.tripID = tripID
        self.linkedTripIDs = linkedTripIDs
        self.title = title
        self.date = date
        self.fuelCostAUD = fuelCostAUD
        self.extrasAUD = extrasAUD
        self.extraItems = extraItems
        self.distanceKM = distanceKM
        self.paidByID = paidByID
        self.paidByName = paidByName
        self.mode = mode
        self.category = category
        self.roundingMode = roundingMode
        self.driverPerk = driverPerk
        self.isReturnTrip = isReturnTrip
        self.wearRateCentsPerKM = wearRateCentsPerKM
        self.includePayIDInShare = includePayIDInShare
        self.participants = participants
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case id, tripID, linkedTripIDs, title, date, fuelCostAUD, extrasAUD, extraItems, distanceKM,
             paidByID, paidByName, mode, category, roundingMode, driverPerk, isReturnTrip,
             wearRateCentsPerKM, includePayIDInShare, participants, notes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        tripID = try c.decodeIfPresent(UUID.self, forKey: .tripID)
        linkedTripIDs = try c.decodeIfPresent([UUID].self, forKey: .linkedTripIDs) ?? []
        title = try c.decode(String.self, forKey: .title)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? .now
        fuelCostAUD = try c.decodeIfPresent(Double.self, forKey: .fuelCostAUD) ?? 0
        extrasAUD = try c.decodeIfPresent(Double.self, forKey: .extrasAUD) ?? 0
        extraItems = try c.decodeIfPresent([SplitExtraItem].self, forKey: .extraItems) ?? []
        distanceKM = try c.decodeIfPresent(Double.self, forKey: .distanceKM)
        paidByID = try c.decodeIfPresent(String.self, forKey: .paidByID) ?? "me"
        paidByName = try c.decodeIfPresent(String.self, forKey: .paidByName) ?? "You"
        mode = try c.decodeIfPresent(SplitMode.self, forKey: .mode) ?? .equal
        category = try c.decodeIfPresent(SplitCategory.self, forKey: .category) ?? .carpool
        roundingMode = try c.decodeIfPresent(SplitRoundingMode.self, forKey: .roundingMode) ?? .exact
        driverPerk = try c.decodeIfPresent(DriverSplitPerk.self, forKey: .driverPerk) ?? .none
        isReturnTrip = try c.decodeIfPresent(Bool.self, forKey: .isReturnTrip) ?? false
        wearRateCentsPerKM = try c.decodeIfPresent(Double.self, forKey: .wearRateCentsPerKM) ?? 0
        includePayIDInShare = try c.decodeIfPresent(Bool.self, forKey: .includePayIDInShare) ?? true
        participants = try c.decodeIfPresent([SplitParticipant].self, forKey: .participants) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    /// Participants who owe the payer (everyone except the payer with amount > 0).
    public var debtors: [SplitParticipant] {
        participants.filter { $0.id != paidByID && $0.amountAUD > 0.005 }
    }

    public var isAllSettled: Bool {
        debtors.allSatisfy { $0.isSettled || $0.remainingAUD < 0.005 }
    }

    public var openCount: Int {
        debtors.filter { !$0.isSettled && $0.remainingAUD > 0.005 }.count
    }

    public var unsettledOwedToMe: Double {
        guard paidByID == "me" else { return 0 }
        return debtors.reduce(0) { $0 + $1.remainingAUD }
    }

    public var unsettledIOwe: Double {
        guard paidByID != "me" else { return 0 }
        return participants.first(where: { $0.id == "me" })?.remainingAUD ?? 0
    }

    /// How much "You" saved on this drive because others chipped in.
    public var savingsForMeAUD: Double {
        let myShare = participants.first(where: { $0.id == "me" })?.amountAUD ?? 0
        return max(0, totalAUD - myShare)
    }

    /// Penny-exact equal split calculator so shares always add up to the exact total.
    public static func calculateEqualAmounts(total: Double, count: Int) -> [Double] {
        guard count > 0 else { return [] }
        let totalCents = Int((max(0, total) * 100.0).rounded())
        let base = totalCents / count
        let remainder = totalCents % count
        return (0..<count).map { idx in
            Double(base + (idx < remainder ? 1 : 0)) / 100.0
        }
    }

    /// Formatted plain-text summary ready for Messages / WhatsApp / AirDrop.
    public func shareSummaryText(payIDProfile: SplitPayIDProfile? = nil) -> String {
        let totalStr = String(format: "$%.2f", totalAUD)
        var lines: [String] = []
        lines.append("FuelTrax Split — \(title) (\(category.rawValue))")
        if let km = distanceKM, km > 0 {
            let effKM = isReturnTrip ? km * 2 : km
            lines.append(String(format: "Total: %@ (%.1f km%@) · Paid by %@", totalStr, effKM, isReturnTrip ? " return" : "", paidByName))
        } else {
            lines.append("Total: \(totalStr) · Paid by \(paidByName)")
        }
        if !extraItems.isEmpty {
            let extrasDesc = extraItems.map { String(format: "%@ $%.2f", $0.title, $0.amountAUD) }.joined(separator: ", ")
            lines.append(String(format: "Fuel: $%.2f + %@", effectiveFuelAUD, extrasDesc))
        } else if effectiveExtrasAUD > 0.005 {
            lines.append(String(format: "Fuel: $%.2f + Extras: $%.2f", effectiveFuelAUD, effectiveExtrasAUD))
        }
        lines.append("")
        for p in participants {
            let amt = String(format: "$%.2f", p.amountAUD)
            if p.id == paidByID {
                lines.append("• \(p.name): \(amt) (paid)")
            } else if p.isSettled || p.remainingAUD < 0.005 {
                let method = p.paymentMethod.map { " via \($0.rawValue)" } ?? ""
                lines.append("• \(p.name): \(amt) ✓ settled\(method)")
            } else if p.paidAmountAUD > 0.005 {
                lines.append(String(format: "• %@: %@ ($%.2f left → owes %@)", p.name, amt, p.remainingAUD, paidByName))
            } else {
                lines.append("• \(p.name): \(amt) → owes \(paidByName)")
            }
        }
        if includePayIDInShare, let profile = payIDProfile, let line = profile.formattedLine {
            lines.append("")
            lines.append("💳 \(line)")
        }
        if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("")
            lines.append("Note: \(notes)")
        }
        return lines.joined(separator: "\n")
    }

    public func reminderText(for participant: SplitParticipant, payIDProfile: SplitPayIDProfile? = nil) -> String {
        let owed = participant.remainingAUD > 0.005 ? participant.remainingAUD : participant.amountAUD
        var msg = String(format: "Hey %@, your share for %@ is $%.2f.", participant.name, title, owed)
        if includePayIDInShare, let line = payIDProfile?.formattedLine {
            msg += " \(line)"
        }
        return msg
    }
}

public struct PersonSplitBalance: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// Positive = they owe you; negative = you owe them.
    public let netAUD: Double
    public let unsettledCount: Int

    public init(id: String, name: String, netAUD: Double, unsettledCount: Int) {
        self.id = id
        self.name = name
        self.netAUD = netAUD
        self.unsettledCount = unsettledCount
    }
}

// MARK: - Firebase Auth & Firestore REST Client

private enum FirebaseAuthError: LocalizedError {
    case invalidCredentials(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidCredentials(let msg): return msg
        case .network(let msg): return msg
        }
    }
}

private struct FirebaseAuthPayload: Decodable {
    let localId: String
    let email: String
    let idToken: String
    let refreshToken: String
    let displayName: String?
}

private struct FirebaseErrorEnvelope: Decodable {
    struct Inner: Decodable { let message: String? }
    let error: Inner?
}

private actor FirebaseRESTClient {
    let config: FirebaseConfig

    init(config: FirebaseConfig) {
        self.config = config
    }

    func signUp(email: String, password: String, displayName: String) async throws -> SocialAccount {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=\(config.apiKey)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["email": email, "password": password, "returnSecureToken": true]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        try validate(data: data, response: response)
        let payload = try JSONDecoder().decode(FirebaseAuthPayload.self, from: data)

        // Persist user profile document to Firestore if enabled.
        let handle = "@" + displayName.lowercased().filter { $0.isLetter || $0.isNumber }
        await upsertUserDocument(uid: payload.localId, email: payload.email, displayName: displayName, handle: handle, idToken: payload.idToken)

        return SocialAccount(
            uid: payload.localId,
            email: payload.email,
            displayName: displayName,
            handle: handle.count > 1 ? handle : "@driver",
            joinedAt: .now,
            idToken: payload.idToken,
            refreshToken: payload.refreshToken,
            isCloudBacked: true
        )
    }

    func signIn(email: String, password: String) async throws -> SocialAccount {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=\(config.apiKey)")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["email": email, "password": password, "returnSecureToken": true]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        try validate(data: data, response: response)
        let payload = try JSONDecoder().decode(FirebaseAuthPayload.self, from: data)

        let fallbackName = email.split(separator: "@").first.map(String.init) ?? "Driver"
        let name = (payload.displayName?.isEmpty == false) ? payload.displayName! : fallbackName
        let handle = "@" + name.lowercased().filter { $0.isLetter || $0.isNumber }

        return SocialAccount(
            uid: payload.localId,
            email: payload.email,
            displayName: name,
            handle: handle.count > 1 ? handle : "@driver",
            joinedAt: .now,
            idToken: payload.idToken,
            refreshToken: payload.refreshToken,
            isCloudBacked: true
        )
    }

    func publishPost(_ post: SocialPost, idToken: String) async {
        guard config.isConfigured else { return }
        let urlStr = "https://firestore.googleapis.com/v1/projects/\(config.projectID)/databases/(default)/documents/posts/\(post.id.uuidString)"
        guard let url = URL(string: urlStr) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")

        var fields: [String: Any] = [
            "kind": ["stringValue": post.kind.rawValue],
            "authorID": ["stringValue": post.authorID],
            "authorName": ["stringValue": post.authorName],
            "title": ["stringValue": post.title],
            "bodyText": ["stringValue": post.bodyText],
            "createdAt": ["timestampValue": ISO8601DateFormatter().string(from: post.createdAt)]
        ]
        if let km = post.distanceKM { fields["distanceKM"] = ["doubleValue": km] }
        if let cost = post.costAUD { fields["costAUD"] = ["doubleValue": cost] }

        req.httpBody = try? JSONSerialization.data(withJSONObject: ["fields": fields])
        _ = try? await URLSession.shared.data(for: req)
    }

    private func upsertUserDocument(uid: String, email: String, displayName: String, handle: String, idToken: String) async {
        guard config.isConfigured else { return }
        let urlStr = "https://firestore.googleapis.com/v1/projects/\(config.projectID)/databases/(default)/documents/users/\(uid)"
        guard let url = URL(string: urlStr) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        let fields: [String: Any] = [
            "email": ["stringValue": email],
            "displayName": ["stringValue": displayName],
            "handle": ["stringValue": handle],
            "joinedAt": ["timestampValue": ISO8601DateFormatter().string(from: Date())]
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["fields": fields])
        _ = try? await URLSession.shared.data(for: req)
    }

    private func validate(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw FirebaseAuthError.network("No response from Firebase.")
        }
        guard (200...299).contains(http.statusCode) else {
            let err = try? JSONDecoder().decode(FirebaseErrorEnvelope.self, from: data)
            let code = err?.error?.message ?? "Authentication failed (\(http.statusCode))."
            let friendly: String
            switch code {
            case "EMAIL_EXISTS": friendly = "An account with this email already exists."
            case "INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD":
                friendly = "Incorrect email or password."
            case "WEAK_PASSWORD : Password should be at least 6 characters":
                friendly = "Password must be at least 6 characters."
            case "INVALID_EMAIL": friendly = "Please enter a valid email address."
            default: friendly = code
            }
            throw FirebaseAuthError.invalidCredentials(friendly)
        }
    }
}

// MARK: - SocialStore (Auth + Friends + Feed + Comments + ShareDrive)

@MainActor
public final class SocialStore: ObservableObject {
    public static let shared = SocialStore()

    @Published public private(set) var account: SocialAccount?
    @Published public private(set) var friends: [SocialFriend] = []
    @Published public private(set) var discoverablePeople: [SocialFriend] = []
    @Published public private(set) var posts: [SocialPost] = []
    @Published public private(set) var splits: [TripSplit] = []
    @Published public private(set) var savedCrews: [SplitCrew] = []
    @Published public var payIDProfile: SplitPayIDProfile = SplitPayIDProfile()
    @Published public var pendingShareDriveSplit: PendingShareDriveSplitPrompt?
    @Published public var activeShareDrive: ShareDriveSession?
    @Published public var pendingShareDriveInvite: ShareDriveInvite?
    @Published public var isAuthenticating = false
    @Published public var authError: String?

    public let firebaseConfig: FirebaseConfig
    private let firebaseClient: FirebaseRESTClient

    private let accountKey = "FuelTrax.social.account.v1"
    private let friendsKey = "FuelTrax.social.friends.v1"
    private let postsKey = "FuelTrax.social.posts.v1"
    private let splitsKey = "FuelTrax.social.splits.v1"
    private let crewsKey = "FuelTrax.social.crews.v1"
    private let payIDKey = "FuelTrax.social.payID.v1"
    private let shareDriveKey = "FuelTrax.social.shareDrive.v1"
    private let inviteKey = "FuelTrax.social.pendingInvite.v1"

    private init() {
        let cfg = FirebaseConfig.load()
        self.firebaseConfig = cfg
        self.firebaseClient = FirebaseRESTClient(config: cfg)
        loadPersistedState()
    }

    public var isSignedIn: Bool { account != nil }

    public var visibleFriends: [SocialFriend] {
        friends.filter { $0.isFollowing && !$0.isBlocked }
    }

    public var visiblePosts: [SocialPost] {
        let blockedIDs = Set(friends.filter(\.isBlocked).map(\.id))
        return posts
            .filter { !blockedIDs.contains($0.authorID) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: Authentication (Firebase Auth REST with seamless local fallback)

    public func signUp(email: String, password: String, displayName: String) async -> Bool {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanEmail.contains("@"), password.count >= 6, !cleanName.isEmpty else {
            authError = "Enter a valid name, email, and a password of at least 6 characters."
            return false
        }
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }

        if firebaseConfig.isConfigured {
            do {
                let created = try await firebaseClient.signUp(email: cleanEmail, password: password, displayName: cleanName)
                account = created
                seedInitialSocialDataIfEmpty()
                persist()
                return true
            } catch {
                authError = error.localizedDescription
                return false
            }
        } else {
            // Local account creation (ready to sync to Firebase once FirebaseConfig.plist keys are added)
            let handle = "@" + cleanName.lowercased().filter { $0.isLetter || $0.isNumber }
            account = SocialAccount(
                uid: UUID().uuidString,
                email: cleanEmail,
                displayName: cleanName,
                handle: handle.count > 1 ? handle : "@driver",
                joinedAt: .now,
                isCloudBacked: false
            )
            seedInitialSocialDataIfEmpty()
            persist()
            return true
        }
    }

    public func signIn(email: String, password: String) async -> Bool {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail.contains("@"), password.count >= 6 else {
            authError = "Enter a valid email and password (6+ characters)."
            return false
        }
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }

        if firebaseConfig.isConfigured {
            do {
                let signed = try await firebaseClient.signIn(email: cleanEmail, password: password)
                account = signed
                seedInitialSocialDataIfEmpty()
                persist()
                return true
            } catch {
                authError = error.localizedDescription
                return false
            }
        } else {
            let name = cleanEmail.split(separator: "@").first.map { $0.capitalized } ?? "Driver"
            let handle = "@" + name.lowercased().filter { $0.isLetter || $0.isNumber }
            account = SocialAccount(
                uid: UUID().uuidString,
                email: cleanEmail,
                displayName: name,
                handle: handle.count > 1 ? handle : "@driver",
                joinedAt: .now,
                isCloudBacked: false
            )
            seedInitialSocialDataIfEmpty()
            persist()
            return true
        }
    }

    public func signOut() {
        account = nil
        activeShareDrive = nil
        pendingShareDriveInvite = nil
        UserDefaults.standard.removeObject(forKey: accountKey)
        UserDefaults.standard.removeObject(forKey: shareDriveKey)
        UserDefaults.standard.removeObject(forKey: inviteKey)
    }

    // MARK: Posts & Comments

    public func createPost(text: String, attachedDistanceKM: Double? = nil, attachedCostAUD: Double? = nil,
                           attachedEfficiency: Double? = nil, vehicleName: String? = nil) {
        guard let account else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isDrive = attachedDistanceKM != nil
        let title: String
        if let km = attachedDistanceKM {
            title = "\(account.displayName) shared a \(Int(km.rounded()))km drive"
        } else {
            title = "\(account.displayName)'s post"
        }
        let post = SocialPost(
            kind: isDrive ? .sharedDrive : .textPost,
            authorID: account.uid,
            authorName: account.displayName,
            title: title,
            bodyText: trimmed,
            createdAt: .now,
            distanceKM: attachedDistanceKM,
            costAUD: attachedCostAUD,
            efficiencyLPer100: attachedEfficiency,
            vehicleName: vehicleName
        )
        posts.insert(post, at: 0)
        persist()
        if let token = account.idToken, firebaseConfig.isConfigured {
            Task { await firebaseClient.publishPost(post, idToken: token) }
        }
    }

    public func addComment(to postID: UUID, text: String, replyingTo parentCommentID: UUID? = nil) {
        guard let account else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let postIdx = posts.firstIndex(where: { $0.id == postID }) else { return }

        if let parentID = parentCommentID,
           let cIdx = posts[postIdx].comments.firstIndex(where: { $0.id == parentID }) {
            let reply = SocialCommentReply(
                authorID: account.uid,
                authorName: account.displayName,
                text: trimmed,
                createdAt: .now
            )
            posts[postIdx].comments[cIdx].replies.append(reply)
        } else {
            let comment = SocialComment(
                authorID: account.uid,
                authorName: account.displayName,
                isFriend: true,
                text: trimmed,
                createdAt: .now
            )
            posts[postIdx].comments.append(comment)
        }
        persist()
    }

    public func toggleLike(postID: UUID, commentID: UUID) {
        guard let pIdx = posts.firstIndex(where: { $0.id == postID }),
              let cIdx = posts[pIdx].comments.firstIndex(where: { $0.id == commentID }) else { return }
        posts[pIdx].comments[cIdx].likedByMe.toggle()
        posts[pIdx].comments[cIdx].likes += posts[pIdx].comments[cIdx].likedByMe ? 1 : -1
        persist()
    }

    public func followCommentAuthor(postID: UUID, commentID: UUID) {
        guard let pIdx = posts.firstIndex(where: { $0.id == postID }),
              let cIdx = posts[pIdx].comments.firstIndex(where: { $0.id == commentID }) else { return }
        let comment = posts[pIdx].comments[cIdx]
        posts[pIdx].comments[cIdx].isFriend = true
        if !friends.contains(where: { $0.id == comment.authorID }) {
            let handle = "@" + comment.authorName.lowercased().filter { $0.isLetter || $0.isNumber }
            friends.append(SocialFriend(
                id: comment.authorID,
                name: comment.authorName,
                handle: handle,
                status: "Online",
                joinedDaysAgo: 3,
                isFollowing: true
            ))
        }
        persist()
    }

    // MARK: Friends Management

    public func toggleFollow(friendID: String) {
        if let idx = friends.firstIndex(where: { $0.id == friendID }) {
            friends[idx].isFollowing.toggle()
            persist()
        } else if let dIdx = discoverablePeople.firstIndex(where: { $0.id == friendID }) {
            var person = discoverablePeople.remove(at: dIdx)
            person.isFollowing = true
            friends.append(person)
            persist()
        }
    }

    public func toggleBlock(friendID: String) {
        guard let idx = friends.firstIndex(where: { $0.id == friendID }) else { return }
        friends[idx].isBlocked.toggle()
        if friends[idx].isBlocked { friends[idx].isFollowing = false }
        persist()
    }

    // MARK: ShareDrive

    public func startShareDrive(with initialFriend: SocialFriend? = nil) {
        guard let account else { return }
        var ids: [String] = []
        var names: [String] = []
        if let initialFriend {
            ids.append(initialFriend.id)
            names.append(initialFriend.name)
        }
        activeShareDrive = ShareDriveSession(
            hostID: account.uid,
            hostName: account.displayName,
            startedAt: .now,
            participantIDs: ids,
            participantNames: names,
            totalDistanceKM: 0,
            estimatedFuelCostAUD: 0
        )
        persist()
    }

    public func addParticipantToShareDrive(_ friend: SocialFriend) {
        guard var session = activeShareDrive,
              session.participantIDs.count < ShareDriveSession.maxOtherParticipants,
              !session.participantIDs.contains(friend.id) else { return }
        session.participantIDs.append(friend.id)
        session.participantNames.append(friend.name)
        activeShareDrive = session
        persist()
    }

    public func removeParticipantFromShareDrive(id: String) {
        guard var session = activeShareDrive,
              let idx = session.participantIDs.firstIndex(of: id) else { return }
        session.participantIDs.remove(at: idx)
        if idx < session.participantNames.count {
            session.participantNames.remove(at: idx)
        }
        activeShareDrive = session
        persist()
    }

    public func leaveAndFinishShareDrive(recordedKM: Double, recordedCostAUD: Double) {
        guard let session = activeShareDrive, let account else { return }
        let finalKM = max(recordedKM, session.totalDistanceKM)
        let finalCost = max(recordedCostAUD, session.estimatedFuelCostAUD)

        // Post recap into Socials automatically when a ShareDrive finishes!
        let partnerText = session.participantNames.isEmpty
            ? account.displayName
            : ([account.displayName] + session.participantNames).joined(separator: " and ")
        let kmDisplay = finalKM >= 0.5 ? "\(Int(finalKM.rounded()))km" : "a"
        let recap = SocialPost(
            kind: .shareDriveRecap,
            authorID: account.uid,
            authorName: account.displayName,
            coAuthorName: session.participantNames.first,
            title: "\(partnerText) completed \(kmDisplay) ShareDrive",
            bodyText: "Live convoy completed together on FuelTrax.",
            createdAt: .now,
            distanceKM: finalKM > 0 ? finalKM : 12.4,
            costAUD: finalCost > 0 ? finalCost : 2.95,
            vehicleName: "ShareDrive"
        )
        posts.insert(recap, at: 0)
        if !session.participantIDs.isEmpty {
            pendingShareDriveSplit = PendingShareDriveSplitPrompt(
                title: "ShareDrive (\(session.participantIDs.count + 1) people)",
                distanceKM: finalKM > 0 ? finalKM : 12.4,
                costAUD: finalCost > 0 ? finalCost : 2.95,
                participantIDs: session.participantIDs,
                participantNames: session.participantNames
            )
        }
        activeShareDrive = nil
        persist()
    }

    public func acceptPendingShareDriveInvite() {
        guard let invite = pendingShareDriveInvite, let account else { return }
        activeShareDrive = ShareDriveSession(
            code: invite.code,
            hostID: "host-\(invite.code)",
            hostName: invite.hostName,
            startedAt: .now,
            participantIDs: ["host-\(invite.code)"],
            participantNames: [invite.hostName]
        )
        pendingShareDriveInvite = nil
        persist()
    }

    public func declinePendingShareDriveInvite() {
        pendingShareDriveInvite = nil
        persist()
    }

    public func handleDeepLink(_ url: URL) -> Bool {
        guard url.scheme == "fueltrax", url.host == "sharedrive" else { return false }
        let parts = url.pathComponents.filter { $0 != "/" }
        if parts.first == "join", parts.count >= 2 {
            let code = parts[1].uppercased()
            pendingShareDriveInvite = ShareDriveInvite(code: code, hostName: "Friend")
            persist()
            return true
        }
        return false
    }

    // MARK: - Splitwise-Style Fuel Splits (Pro)

    /// Recently split-with people (auto-remembered across drives even without Socials sign-in).
    public var recentSplitPeople: [SplitCrewMember] {
        var seen: Set<String> = ["me"]
        var result: [SplitCrewMember] = []
        for split in splits {
            for p in split.participants where !seen.contains(p.id) && !p.name.hasPrefix("Passenger ") {
                seen.insert(p.id)
                result.append(SplitCrewMember(id: p.id, name: p.name))
            }
        }
        return result
    }

    public func renameParticipant(splitID: UUID, participantID: String, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let sIdx = splits.firstIndex(where: { $0.id == splitID }),
              let pIdx = splits[sIdx].participants.firstIndex(where: { $0.id == participantID }) else { return }
        splits[sIdx].participants[pIdx].name = trimmed
        if splits[sIdx].paidByID == participantID {
            splits[sIdx].paidByName = trimmed
        }
        persist()
    }

    public func settleTransfer(_ transfer: SimplifiedTransfer) {
        if transfer.toID == "me" {
            settlePerson(personID: transfer.fromID)
        } else if transfer.fromID == "me" {
            settlePerson(personID: transfer.toID)
        } else {
            let now = Date.now
            for sIdx in splits.indices where splits[sIdx].paidByID == transfer.toID {
                if let pIdx = splits[sIdx].participants.firstIndex(where: { $0.id == transfer.fromID && !$0.isSettled }) {
                    splits[sIdx].participants[pIdx].isSettled = true
                    splits[sIdx].participants[pIdx].settledAt = now
                    splits[sIdx].participants[pIdx].paidAmountAUD = splits[sIdx].participants[pIdx].amountAUD
                }
            }
            persist()
        }
    }

    public func split(for tripID: UUID) -> TripSplit? {
        splits.first { $0.tripID == tripID || $0.linkedTripIDs.contains(tripID) }
    }

    public func saveSplit(_ split: TripSplit) {
        if let idx = splits.firstIndex(where: { $0.id == split.id || (split.tripID != nil && $0.tripID == split.tripID) }) {
            splits[idx] = split
        } else {
            splits.insert(split, at: 0)
        }
        persist()
    }

    public func deleteSplit(id: UUID) {
        splits.removeAll { $0.id == id }
        persist()
    }

    public func toggleSettled(splitID: UUID, participantID: String, method: SplitPaymentMethod? = nil) {
        guard let sIdx = splits.firstIndex(where: { $0.id == splitID }),
              let pIdx = splits[sIdx].participants.firstIndex(where: { $0.id == participantID }) else { return }
        let next = !splits[sIdx].participants[pIdx].isSettled
        splits[sIdx].participants[pIdx].isSettled = next
        splits[sIdx].participants[pIdx].settledAt = next ? .now : nil
        splits[sIdx].participants[pIdx].paidAmountAUD = next ? splits[sIdx].participants[pIdx].amountAUD : 0
        if let method { splits[sIdx].participants[pIdx].paymentMethod = next ? method : nil }
        persist()
    }

    public func recordPayment(splitID: UUID, participantID: String, amount: Double, method: SplitPaymentMethod) {
        guard let sIdx = splits.firstIndex(where: { $0.id == splitID }),
              let pIdx = splits[sIdx].participants.firstIndex(where: { $0.id == participantID }) else { return }
        let total = splits[sIdx].participants[pIdx].amountAUD
        let updatedPaid = min(total, max(0, splits[sIdx].participants[pIdx].paidAmountAUD + amount))
        splits[sIdx].participants[pIdx].paidAmountAUD = updatedPaid
        splits[sIdx].participants[pIdx].paymentMethod = method
        if updatedPaid >= total - 0.005 {
            splits[sIdx].participants[pIdx].isSettled = true
            splits[sIdx].participants[pIdx].settledAt = .now
        } else {
            splits[sIdx].participants[pIdx].isSettled = false
            splits[sIdx].participants[pIdx].settledAt = nil
        }
        persist()
    }

    public func settleAll(splitID: UUID, method: SplitPaymentMethod? = nil) {
        guard let sIdx = splits.firstIndex(where: { $0.id == splitID }) else { return }
        let now = Date.now
        for i in splits[sIdx].participants.indices {
            splits[sIdx].participants[i].isSettled = true
            splits[sIdx].participants[i].settledAt = now
            splits[sIdx].participants[i].paidAmountAUD = splits[sIdx].participants[i].amountAUD
            if let method { splits[sIdx].participants[i].paymentMethod = method }
        }
        persist()
    }

    public func unsettleAll(splitID: UUID) {
        guard let sIdx = splits.firstIndex(where: { $0.id == splitID }) else { return }
        for i in splits[sIdx].participants.indices where splits[sIdx].participants[i].id != splits[sIdx].paidByID {
            splits[sIdx].participants[i].isSettled = false
            splits[sIdx].participants[i].settledAt = nil
            splits[sIdx].participants[i].paidAmountAUD = 0
        }
        persist()
    }

    public func settlePerson(personID: String, method: SplitPaymentMethod = .payID) {
        let now = Date.now
        for sIdx in splits.indices {
            if splits[sIdx].paidByID == "me" {
                if let pIdx = splits[sIdx].participants.firstIndex(where: { $0.id == personID && !$0.isSettled }) {
                    splits[sIdx].participants[pIdx].isSettled = true
                    splits[sIdx].participants[pIdx].settledAt = now
                    splits[sIdx].participants[pIdx].paidAmountAUD = splits[sIdx].participants[pIdx].amountAUD
                    splits[sIdx].participants[pIdx].paymentMethod = method
                }
            } else if splits[sIdx].paidByID == personID {
                if let meIdx = splits[sIdx].participants.firstIndex(where: { $0.id == "me" && !$0.isSettled }) {
                    splits[sIdx].participants[meIdx].isSettled = true
                    splits[sIdx].participants[meIdx].settledAt = now
                    splits[sIdx].participants[meIdx].paidAmountAUD = splits[sIdx].participants[meIdx].amountAUD
                    splits[sIdx].participants[meIdx].paymentMethod = method
                }
            }
        }
        persist()
    }

    /// 1-Tap Quick Split (e.g. "2 ways", "3 ways", or using a Saved Crew).
    @discardableResult
    public func quickSplit(tripID: UUID, title: String, costAUD: Double, distanceKM: Double?,
                           wayCount: Int? = nil, crew: SplitCrew? = nil) -> TripSplit {
        var people: [SplitParticipant] = [
            SplitParticipant(id: "me", name: "You", isCurrentUser: true, amountAUD: 0, customValue: 1, isSettled: true)
        ]
        if let crew {
            for m in crew.members where m.id != "me" {
                people.append(SplitParticipant(id: m.id, name: m.name, isCurrentUser: false, amountAUD: 0, customValue: 1))
            }
        } else if let count = wayCount, count >= 2 {
            let friendPool = visibleFriends
            for idx in 0..<(count - 1) {
                if idx < friendPool.count {
                    let f = friendPool[idx]
                    people.append(SplitParticipant(id: f.id, name: f.name, isCurrentUser: false, amountAUD: 0, customValue: 1))
                } else {
                    people.append(SplitParticipant(id: "guest-p\(idx + 1)", name: "Passenger \(idx + 1)", isCurrentUser: false, amountAUD: 0, customValue: 1))
                }
            }
        }
        let amounts = TripSplit.calculateEqualAmounts(total: costAUD, count: people.count)
        for i in people.indices {
            people[i].amountAUD = amounts[i]
            if people[i].id == "me" { people[i].paidAmountAUD = amounts[i] }
        }
        let split = TripSplit(
            tripID: tripID,
            title: title,
            date: .now,
            fuelCostAUD: costAUD,
            distanceKM: distanceKM,
            paidByID: "me",
            paidByName: "You",
            mode: .equal,
            category: crew?.isDefaultCarpool == true ? .carpool : .roadTrip,
            includePayIDInShare: payIDProfile.autoInclude,
            participants: people
        )
        saveSplit(split)
        return split
    }

    // MARK: Saved Crews & PayID

    public func saveCrew(name: String, participants: [SplitParticipant], isDefaultCarpool: Bool = false) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let members = participants
            .filter { $0.id != "me" }
            .map { SplitCrewMember(id: $0.id, name: $0.name) }
        guard !members.isEmpty else { return }
        if isDefaultCarpool {
            for i in savedCrews.indices { savedCrews[i].isDefaultCarpool = false }
        }
        if let idx = savedCrews.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            savedCrews[idx].members = members
            savedCrews[idx].isDefaultCarpool = isDefaultCarpool
        } else {
            savedCrews.insert(SplitCrew(name: trimmed, members: members, isDefaultCarpool: isDefaultCarpool), at: 0)
        }
        persist()
    }

    public func deleteCrew(id: UUID) {
        savedCrews.removeAll { $0.id == id }
        persist()
    }

    public func updatePayIDProfile(_ profile: SplitPayIDProfile) {
        payIDProfile = profile
        persist()
    }

    // MARK: Splitwise Balances, Debt Simplification & Insights

    /// Splitwise-style net balances per person (positive = they owe you, negative = you owe them).
    public func personBalances() -> [PersonSplitBalance] {
        var totals: [String: (name: String, net: Double, count: Int)] = [:]

        for split in splits {
            if split.paidByID == "me" {
                for p in split.participants where p.id != "me" && p.remainingAUD > 0.005 {
                    let cur = totals[p.id] ?? (p.name, 0, 0)
                    totals[p.id] = (cur.name, cur.net + p.remainingAUD, cur.count + 1)
                }
            } else {
                if let me = split.participants.first(where: { $0.id == "me" && $0.remainingAUD > 0.005 }) {
                    let payerID = split.paidByID
                    let cur = totals[payerID] ?? (split.paidByName, 0, 0)
                    totals[payerID] = (cur.name, cur.net - me.remainingAUD, cur.count + 1)
                }
            }
        }

        return totals
            .filter { abs($0.value.net) > 0.005 }
            .map { PersonSplitBalance(id: $0.key, name: $0.value.name, netAUD: $0.value.net, unsettledCount: $0.value.count) }
            .sorted { abs($0.netAUD) > abs($1.netAUD) }
    }

    /// Splitwise-style minimum-transfer debt simplifier across all open splits.
    public func simplifiedTransfers() -> [SimplifiedTransfer] {
        var netByPerson: [String: (name: String, net: Double)] = [:]
        for split in splits {
            for p in split.participants where p.id != split.paidByID && p.remainingAUD > 0.005 {
                let amt = p.remainingAUD
                let debtor = netByPerson[p.id] ?? (p.name, 0)
                netByPerson[p.id] = (debtor.name, debtor.net - amt)
                let creditor = netByPerson[split.paidByID] ?? (split.paidByName, 0)
                netByPerson[split.paidByID] = (creditor.name, creditor.net + amt)
            }
        }

        var debtors = netByPerson
            .filter { $0.value.net < -0.005 }
            .map { (id: $0.key, name: $0.value.name, amt: -$0.value.net) }
            .sorted { $0.amt > $1.amt }
        var creditors = netByPerson
            .filter { $0.value.net > 0.005 }
            .map { (id: $0.key, name: $0.value.name, amt: $0.value.net) }
            .sorted { $0.amt > $1.amt }

        var transfers: [SimplifiedTransfer] = []
        var dIdx = 0
        var cIdx = 0
        while dIdx < debtors.count && cIdx < creditors.count {
            let pay = min(debtors[dIdx].amt, creditors[cIdx].amt)
            if pay > 0.005 {
                transfers.append(SimplifiedTransfer(
                    fromID: debtors[dIdx].id,
                    fromName: debtors[dIdx].name,
                    toID: creditors[cIdx].id,
                    toName: creditors[cIdx].name,
                    amountAUD: (pay * 100.0).rounded() / 100.0
                ))
            }
            debtors[dIdx].amt -= pay
            creditors[cIdx].amt -= pay
            if debtors[dIdx].amt < 0.005 { dIdx += 1 }
            if creditors[cIdx].amt < 0.005 { cIdx += 1 }
        }
        return transfers
    }

    public func splitsInvolving(personID: String) -> [TripSplit] {
        splits.filter { split in
            split.paidByID == personID || split.participants.contains(where: { $0.id == personID })
        }
    }

    public func totalSavedBySplitting(thisMonthOnly: Bool = false) -> Double {
        let cal = Calendar.current
        let now = Date.now
        return splits
            .filter { !thisMonthOnly || cal.isDate($0.date, equalTo: now, toGranularity: .month) }
            .reduce(0) { $0 + $1.savingsForMeAUD }
    }

    public func postSplitToSocials(_ split: TripSplit) {
        let authorID = account?.uid ?? "me"
        let authorName = account?.displayName ?? "You"
        let post = SocialPost(
            kind: .sharedDrive,
            authorID: authorID,
            authorName: authorName,
            title: "\(authorName) split \(split.title) (\(split.participants.count) ways)",
            bodyText: String(format: "Total $%.2f · %@ · %@", split.totalAUD, split.mode.rawValue, split.category.rawValue),
            createdAt: .now,
            distanceKM: split.distanceKM,
            costAUD: split.totalAUD,
            vehicleName: split.category.rawValue
        )
        posts.insert(post, at: 0)
        persist()
    }

    public func exportSplitsCSV() -> String {
        var rows = ["Date,Title,Category,Mode,Total AUD,Paid By,Participant,Share AUD,Paid AUD,Remaining AUD,Status,Method"]
        let df = ISO8601DateFormatter()
        for split in splits {
            let dateStr = df.string(from: split.date)
            let safeTitle = split.title.replacingOccurrences(of: "\"", with: "\"\"")
            for p in split.participants {
                let status = p.id == split.paidByID ? "Payer" : (p.isSettled ? "Settled" : (p.paidAmountAUD > 0 ? "Partial" : "Open"))
                let method = p.paymentMethod?.rawValue ?? ""
                rows.append("\"\(dateStr)\",\"\(safeTitle)\",\"\(split.category.rawValue)\",\"\(split.mode.rawValue)\",\(String(format: "%.2f", split.totalAUD)),\"\(split.paidByName)\",\"\(p.name)\",\(String(format: "%.2f", p.amountAUD)),\(String(format: "%.2f", p.paidAmountAUD)),\(String(format: "%.2f", p.remainingAUD)),\"\(status)\",\"\(method)\"")
            }
        }
        return rows.joined(separator: "\n")
    }

    public var totalOwedToMe: Double {
        personBalances().filter { $0.netAUD > 0 }.reduce(0) { $0 + $1.netAUD }
    }

    public var totalIOwe: Double {
        personBalances().filter { $0.netAUD < 0 }.reduce(0) { $0 + abs($1.netAUD) }
    }

    // MARK: Persistence & Seed

    private func loadPersistedState() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: accountKey) {
            account = try? JSONDecoder().decode(SocialAccount.self, from: data)
        }
        if let data = defaults.data(forKey: friendsKey) {
            friends = (try? JSONDecoder().decode([SocialFriend].self, from: data)) ?? []
        }
        if let data = defaults.data(forKey: postsKey) {
            posts = (try? JSONDecoder().decode([SocialPost].self, from: data)) ?? []
        }
        if let data = defaults.data(forKey: splitsKey) {
            splits = (try? JSONDecoder().decode([TripSplit].self, from: data)) ?? []
        }
        if let data = defaults.data(forKey: crewsKey) {
            savedCrews = (try? JSONDecoder().decode([SplitCrew].self, from: data)) ?? []
        }
        if let data = defaults.data(forKey: payIDKey),
           let decoded = try? JSONDecoder().decode(SplitPayIDProfile.self, from: data) {
            payIDProfile = decoded
        }
        if let data = defaults.data(forKey: shareDriveKey) {
            activeShareDrive = try? JSONDecoder().decode(ShareDriveSession.self, from: data)
        }
        if let data = defaults.data(forKey: inviteKey) {
            pendingShareDriveInvite = try? JSONDecoder().decode(ShareDriveInvite.self, from: data)
        }
        if discoverablePeople.isEmpty {
            discoverablePeople = [
                SocialFriend(id: "disc-1", name: "Liam", handle: "@liam4wd", status: "Online", joinedDaysAgo: 9, isFollowing: false, avatarColorHex: "#38A3FF", latestVehicle: "HiLux SR5", totalKm: 1_240),
                SocialFriend(id: "disc-2", name: "Chloe", handle: "@chloemel", status: "Parked", joinedDaysAgo: 21, isFollowing: false, avatarColorHex: "#3CD670", latestVehicle: "RAV4 Hybrid", totalKm: 890),
                SocialFriend(id: "disc-3", name: "Jack", handle: "@jacktouring", status: "Driving", joinedDaysAgo: 4, isFollowing: false, avatarColorHex: "#F5A524", latestVehicle: "Ranger Wildtrak", totalKm: 2_150)
            ]
        }
    }

    private func seedInitialSocialDataIfEmpty() {
        if friends.isEmpty {
            friends = [
                SocialFriend(id: "friend-1", name: "Tim", handle: "@timdrives", status: "Driving", joinedDaysAgo: 12, isFollowing: true, avatarColorHex: "#FFD138", latestVehicle: "LandCruiser 300", totalKm: 940),
                SocialFriend(id: "friend-2", name: "Karen", handle: "@karen", status: "Online", joinedDaysAgo: 18, isFollowing: true, avatarColorHex: "#3CD670", latestVehicle: "Prado 250", totalKm: 620),
                SocialFriend(id: "friend-3", name: "Josh", handle: "@joshv8", status: "Parked", joinedDaysAgo: 5, isFollowing: true, avatarColorHex: "#38A3FF", latestVehicle: "Subaru Outback", totalKm: 410)
            ]
        }
        if posts.isEmpty {
            posts = [
                SocialPost(
                    kind: .sharedDrive,
                    authorID: "friend-1",
                    authorName: "Tim",
                    title: "Tim shared a 20km drive",
                    bodyText: "Morning coastal run — averaged 7.4 L/100 km!",
                    createdAt: Date().addingTimeInterval(-23 * 60),
                    distanceKM: 20.0,
                    costAUD: 3.62,
                    efficiencyLPer100: 7.4,
                    vehicleName: "LandCruiser 300",
                    comments: [
                        SocialComment(
                            authorID: "friend-2",
                            authorName: "Karen",
                            isFriend: true,
                            text: "That is so cool!",
                            createdAt: Date().addingTimeInterval(-15 * 60),
                            likes: 4
                        ),
                        SocialComment(
                            authorID: "unknown-99",
                            authorName: "Alex",
                            isFriend: false,
                            text: "Amazing long drive!",
                            createdAt: Date().addingTimeInterval(-10 * 60),
                            likes: 2,
                            replies: [
                                SocialCommentReply(
                                    authorID: "friend-2",
                                    authorName: "Karen",
                                    text: "20km on the dot.",
                                    createdAt: Date().addingTimeInterval(-7 * 60),
                                    likes: 1
                                )
                            ]
                        )
                    ]
                ),
                SocialPost(
                    kind: .textPost,
                    authorID: "friend-3",
                    authorName: "Josh",
                    title: "Josh's post",
                    bodyText: "Diesel just dropped 12 c/L at Liberty down the road — worth filling up today!",
                    createdAt: Date().addingTimeInterval(-2 * 3_600),
                    comments: []
                ),
                SocialPost(
                    kind: .shareDriveRecap,
                    authorID: "friend-2",
                    authorName: "Karen",
                    coAuthorName: "Josh",
                    title: "Karen and Josh completed a 29km ShareDrive",
                    bodyText: "Smooth convoy run out to the peninsula.",
                    createdAt: Date().addingTimeInterval(-2 * 86_400),
                    distanceKM: 29.0,
                    costAUD: 5.48,
                    efficiencyLPer100: 7.8,
                    vehicleName: "Prado 250",
                    comments: []
                )
            ]
        }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        if let account, let data = try? JSONEncoder().encode(account) {
            defaults.set(data, forKey: accountKey)
        }
        if let data = try? JSONEncoder().encode(friends) {
            defaults.set(data, forKey: friendsKey)
        }
        if let data = try? JSONEncoder().encode(posts) {
            defaults.set(data, forKey: postsKey)
        }
        if let data = try? JSONEncoder().encode(splits) {
            defaults.set(data, forKey: splitsKey)
        }
        if let data = try? JSONEncoder().encode(savedCrews) {
            defaults.set(data, forKey: crewsKey)
        }
        if let data = try? JSONEncoder().encode(payIDProfile) {
            defaults.set(data, forKey: payIDKey)
        }
        if let activeShareDrive, let data = try? JSONEncoder().encode(activeShareDrive) {
            defaults.set(data, forKey: shareDriveKey)
        } else {
            defaults.removeObject(forKey: shareDriveKey)
        }
        if let pendingShareDriveInvite, let data = try? JSONEncoder().encode(pendingShareDriveInvite) {
            defaults.set(data, forKey: inviteKey)
        } else {
            defaults.removeObject(forKey: inviteKey)
        }
    }
}
