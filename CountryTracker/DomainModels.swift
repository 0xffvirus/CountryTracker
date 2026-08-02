import Foundation
import SwiftData

enum TripType: String, Codable, CaseIterable, Identifiable {
    case normal = "Normal visit"
    case residence = "Residence"
    case work = "Work trip"
    case airportTransit = "Airport transit"
    case sameDay = "Same-day visit"
    case overflight = "Overflight"
    case unknown = "Unknown / needs review"
    var id: String { rawValue }
}

enum TripSource: String, Codable, CaseIterable {
    case automatic = "Automatically detected"
    case photo = "Restored from photo history"
    case manual = "Manually entered"
    case corrected = "Manually corrected"
}

enum ConfidenceLevel: String, Codable, CaseIterable {
    case confirmed = "Confirmed"
    case high = "High confidence"
    case likely = "Likely"
    case limited = "Limited evidence"
    case review = "Needs review"

    var isUncertain: Bool { self == .limited || self == .review }
}

enum RuleCategory: String, Codable, CaseIterable, Identifiable {
    case visitor = "Visitor stay limit"
    case calendarTax = "Calendar-year tax residency"
    case rollingTax = "Rolling tax residency"
    case minimumPresence = "Minimum physical presence"
    case maximumAbsence = "Maximum absence"
    case citizenship = "Citizenship presence"
    case permanentResidence = "Permanent-residency presence"
    case custom = "Custom rule"
    var id: String { rawValue }
}

enum RulePeriod: String, Codable, CaseIterable, Identifiable {
    case rolling = "Rolling period"
    case calendarYear = "Calendar year"
    case fixed = "Fixed period"
    var id: String { rawValue }
}

enum RuleGoal: String, Codable, CaseIterable, Identifiable {
    case maximum = "Stay below a maximum"
    case minimum = "Reach a minimum"
    var id: String { rawValue }
}

enum RuleStatus: String, Codable {
    case safe = "Safe"
    case approaching = "Approaching limit"
    case reached = "Limit reached"
    case overstay = "Over limit"
    case completed = "Requirement completed"
    case atRisk = "Requirement at risk"
    case insufficient = "Insufficient evidence"
    case paused = "Tracking paused"
    case empty = "No travel history"
}

@Model
final class Trip {
    @Attribute(.unique) var id: UUID
    var countryCode: String
    var arrival: Date
    var departure: Date?
    var isOngoing: Bool
    var typeRaw: String
    var sourceRaw: String
    var confidenceRaw: String
    var notes: String
    var excludedRuleIDs: [String]
    var createdAt: Date
    var lastModified: Date
    var arrivalTimeZoneIdentifier: String
    var departureTimeZoneIdentifier: String

    init(id: UUID = UUID(), countryCode: String, arrival: Date, departure: Date? = nil,
         isOngoing: Bool = false, type: TripType = .normal, source: TripSource = .manual,
         confidence: ConfidenceLevel = .confirmed, notes: String = "",
         excludedRuleIDs: [String] = [], createdAt: Date = .now,
         arrivalTimeZoneIdentifier: String = TimeZone.autoupdatingCurrent.identifier,
         departureTimeZoneIdentifier: String = TimeZone.autoupdatingCurrent.identifier) {
        self.id = id
        self.countryCode = countryCode
        self.arrival = arrival
        self.departure = departure
        self.isOngoing = isOngoing
        self.typeRaw = type.rawValue
        self.sourceRaw = source.rawValue
        self.confidenceRaw = confidence.rawValue
        self.notes = notes
        self.excludedRuleIDs = excludedRuleIDs
        self.createdAt = createdAt
        self.lastModified = createdAt
        self.arrivalTimeZoneIdentifier = arrivalTimeZoneIdentifier
        self.departureTimeZoneIdentifier = departureTimeZoneIdentifier
    }

    var type: TripType {
        get { TripType(rawValue: typeRaw) ?? .normal }
        set { typeRaw = newValue.rawValue }
    }
    var source: TripSource {
        get { TripSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }
    var confidence: ConfidenceLevel {
        get { ConfidenceLevel(rawValue: confidenceRaw) ?? .review }
        set { confidenceRaw = newValue.rawValue }
    }
}

@Model
final class TrackingRule {
    @Attribute(.unique) var id: UUID
    var name: String
    var targetCode: String
    var categoryRaw: String
    var goalRaw: String
    var threshold: Int
    var periodRaw: String
    var windowDays: Int
    var fixedStart: Date?
    var fixedEnd: Date?
    var countsArrival: Bool
    var countsDeparture: Bool
    var countsTransit: Bool
    var includesUncertain: Bool
    var warningThresholds: [Int]
    var notes: String
    var isPaused: Bool
    var isFavorite: Bool
    var sortOrder: Int

    init(id: UUID = UUID(), name: String, targetCode: String, category: RuleCategory,
         goal: RuleGoal = .maximum, threshold: Int, period: RulePeriod,
         windowDays: Int = 365, fixedStart: Date? = nil, fixedEnd: Date? = nil,
         countsArrival: Bool = true, countsDeparture: Bool = true,
         countsTransit: Bool = false, includesUncertain: Bool = false,
         warningThresholds: [Int] = [30, 14, 7, 3, 1, 0], notes: String = "",
         isPaused: Bool = false, isFavorite: Bool = false, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.targetCode = targetCode
        self.categoryRaw = category.rawValue
        self.goalRaw = goal.rawValue
        self.threshold = threshold
        self.periodRaw = period.rawValue
        self.windowDays = windowDays
        self.fixedStart = fixedStart
        self.fixedEnd = fixedEnd
        self.countsArrival = countsArrival
        self.countsDeparture = countsDeparture
        self.countsTransit = countsTransit
        self.includesUncertain = includesUncertain
        self.warningThresholds = warningThresholds
        self.notes = notes
        self.isPaused = isPaused
        self.isFavorite = isFavorite
        self.sortOrder = sortOrder
    }

    var category: RuleCategory {
        get { RuleCategory(rawValue: categoryRaw) ?? .custom }
        set { categoryRaw = newValue.rawValue }
    }
    var goal: RuleGoal {
        get { RuleGoal(rawValue: goalRaw) ?? .maximum }
        set { goalRaw = newValue.rawValue }
    }
    var period: RulePeriod {
        get { RulePeriod(rawValue: periodRaw) ?? .rolling }
        set { periodRaw = newValue.rawValue }
    }
}

@Model
final class CustomRegion {
    @Attribute(.unique) var code: String
    var name: String
    var countryCodes: [String]
    init(code: String = "REGION-\(UUID().uuidString)", name: String, countryCodes: [String]) {
        self.code = code; self.name = name; self.countryCodes = countryCodes
    }
}

@Model
final class PhotoTripSuggestion {
    @Attribute(.unique) var id: UUID
    var countryCode: String
    var arrival: Date
    var departure: Date
    var confidenceRaw: String
    var evidenceCount: Int
    var status: String
    init(countryCode: String, arrival: Date, departure: Date, confidence: ConfidenceLevel, evidenceCount: Int) {
        self.id = UUID(); self.countryCode = countryCode; self.arrival = arrival; self.departure = departure
        self.confidenceRaw = confidence.rawValue; self.evidenceCount = evidenceCount; self.status = "pending"
    }
    var confidence: ConfidenceLevel { ConfidenceLevel(rawValue: confidenceRaw) ?? .review }
}

struct CountryInfo: Identifiable, Hashable, Codable {
    let code: String
    let name: String
    var id: String { code }
    var flag: String { CountryCatalog.flag(for: code) }
}

enum CountryCatalog {
    static let schengenCodes: Set<String> = [
        "AT","BE","BG","HR","CZ","DK","EE","FI","FR","DE","GR","HU","IS","IT",
        "LV","LI","LT","LU","MT","NL","NO","PL","PT","RO","SK","SI","ES","SE","CH"
    ]

    static var all: [CountryInfo] {
        Locale.Region.isoRegions.compactMap { region in
            guard let name = Locale.current.localizedString(forRegionCode: region.identifier) else { return nil }
            return CountryInfo(code: region.identifier, name: name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func name(for code: String, customRegions: [CustomRegion] = []) -> String {
        if code == "SCHENGEN" { return "Schengen Area" }
        if let region = customRegions.first(where: { $0.code == code }) { return region.name }
        return Locale.current.localizedString(forRegionCode: code) ?? code
    }

    static func flag(for code: String) -> String {
        if code == "SCHENGEN" || code.hasPrefix("REGION-") { return "🌍" }
        let base: UInt32 = 127397
        return code.uppercased().unicodeScalars.compactMap { UnicodeScalar(base + $0.value) }.map(String.init).joined()
    }

    static func contains(countryCode: String, targetCode: String, customRegions: [CustomRegion]) -> Bool {
        if targetCode == "SCHENGEN" { return schengenCodes.contains(countryCode) }
        if let region = customRegions.first(where: { $0.code == targetCode }) {
            return region.countryCodes.contains(countryCode)
        }
        return countryCode == targetCode
    }
}

struct DateIntervalSelection: Equatable {
    var start: Date
    var end: Date
}

enum HomeDateFilter: String, CaseIterable, Identifiable {
    case thisYear = "This year"
    case lastYear = "Last year"
    case sixMonths = "Last 6 months"
    case custom = "Custom"
    var id: String { rawValue }
}
