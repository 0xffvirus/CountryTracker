import CoreLocation
import Foundation
import Observation
import Photos
import SwiftData
import MapKit
#if canImport(WidgetKit)
import WidgetKit
#endif

@Observable
final class AppPreferences {
    private let defaults: UserDefaults
    var onboardingCompleted: Bool { didSet { defaults.set(onboardingCompleted, forKey: "onboardingCompleted") } }
    var residenceCountry: String { didSet { defaults.set(residenceCountry, forKey: "residenceCountry") } }
    var citizenshipCountry: String { didSet { defaults.set(citizenshipCountry, forKey: "citizenshipCountry") } }
    var automaticTracking: Bool { didSet { defaults.set(automaticTracking, forKey: "automaticTracking") } }
    var trackingPaused: Bool { didSet { defaults.set(trackingPaused, forKey: "trackingPaused") } }
    var firstWeekday: Int { didSet { defaults.set(firstWeekday, forKey: "firstWeekday") } }
    var dateFormat: String { didSet { defaults.set(dateFormat, forKey: "dateFormat") } }
    var defaultFilterRaw: String { didSet { defaults.set(defaultFilterRaw, forKey: "defaultFilter") } }
    var hideCountryWhenLocked: Bool { didSet { defaults.set(hideCountryWhenLocked, forKey: "hideCountryWhenLocked") } }
    var numericWidgetsOnly: Bool { didSet { defaults.set(numericWidgetsOnly, forKey: "numericWidgetsOnly") } }
    var hideLockWarnings: Bool { didSet { defaults.set(hideLockWarnings, forKey: "hideLockWarnings") } }
    var genericWidgetLabels: Bool { didSet { defaults.set(genericWidgetLabels, forKey: "genericWidgetLabels") } }
    var showWidgetUncertainDays: Bool { didSet { defaults.set(showWidgetUncertainDays, forKey: "showWidgetUncertainDays") } }
    var showWidgetStatistics: Bool { didSet { defaults.set(showWidgetStatistics, forKey: "showWidgetStatistics") } }
    var defaultWarningDays: Int { didSet { defaults.set(defaultWarningDays, forKey: "defaultWarningDays") } }
    var use24HourTime: Bool { didSet { defaults.set(use24HourTime, forKey: "use24HourTime") } }
    var showCalendarFlags: Bool { didSet { defaults.set(showCalendarFlags, forKey: "showCalendarFlags") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        onboardingCompleted = defaults.bool(forKey: "onboardingCompleted")
        residenceCountry = defaults.string(forKey: "residenceCountry") ?? ""
        citizenshipCountry = defaults.string(forKey: "citizenshipCountry") ?? ""
        automaticTracking = defaults.object(forKey: "automaticTracking") == nil ? true : defaults.bool(forKey: "automaticTracking")
        trackingPaused = defaults.bool(forKey: "trackingPaused")
        firstWeekday = defaults.object(forKey: "firstWeekday") == nil ? 2 : defaults.integer(forKey: "firstWeekday")
        dateFormat = defaults.string(forKey: "dateFormat") ?? "Medium"
        defaultFilterRaw = defaults.string(forKey: "defaultFilter") ?? HomeDateFilter.thisYear.rawValue
        hideCountryWhenLocked = defaults.bool(forKey: "hideCountryWhenLocked")
        numericWidgetsOnly = defaults.bool(forKey: "numericWidgetsOnly")
        hideLockWarnings = defaults.bool(forKey: "hideLockWarnings")
        genericWidgetLabels = defaults.bool(forKey: "genericWidgetLabels")
        showWidgetUncertainDays = defaults.object(forKey: "showWidgetUncertainDays") == nil ? true : defaults.bool(forKey: "showWidgetUncertainDays")
        showWidgetStatistics = defaults.object(forKey: "showWidgetStatistics") == nil ? true : defaults.bool(forKey: "showWidgetStatistics")
        defaultWarningDays = defaults.object(forKey: "defaultWarningDays") == nil ? 14 : defaults.integer(forKey: "defaultWarningDays")
        use24HourTime = defaults.bool(forKey: "use24HourTime")
        showCalendarFlags = defaults.object(forKey: "showCalendarFlags") == nil ? true : defaults.bool(forKey: "showCalendarFlags")
    }

    func reset() {
        let keys = ["onboardingCompleted", "residenceCountry", "citizenshipCountry", "automaticTracking", "trackingPaused",
                    "firstWeekday", "dateFormat", "defaultFilter", "hideCountryWhenLocked", "numericWidgetsOnly",
                    "hideLockWarnings", "genericWidgetLabels", "showWidgetUncertainDays", "showWidgetStatistics",
                    "defaultWarningDays", "use24HourTime", "showCalendarFlags"]
        keys.forEach(defaults.removeObject(forKey:))
        onboardingCompleted = false; residenceCountry = ""; citizenshipCountry = ""; automaticTracking = true
        trackingPaused = false; firstWeekday = 2; dateFormat = "Medium"; defaultFilterRaw = HomeDateFilter.thisYear.rawValue
        hideCountryWhenLocked = false; numericWidgetsOnly = false; hideLockWarnings = false
        genericWidgetLabels = false; showWidgetUncertainDays = true; showWidgetStatistics = true
        defaultWarningDays = 14; use24HourTime = false; showCalendarFlags = true
    }

    func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        switch dateFormat {
        case "Day first": formatter.dateFormat = "dd/MM/yyyy"
        case "ISO": formatter.dateFormat = "yyyy-MM-dd"
        default: formatter.dateStyle = .medium
        }
        return formatter.string(from: date)
    }

    func formattedDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        switch dateFormat {
        case "Day first": formatter.dateFormat = use24HourTime ? "dd/MM/yyyy HH:mm" : "dd/MM/yyyy h:mm a"
        case "ISO": formatter.dateFormat = use24HourTime ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd h:mm a"
        default:
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            if use24HourTime { formatter.dateFormat = "MMM d, yyyy HH:mm" }
        }
        return formatter.string(from: date)
    }
}

@Observable
final class LocationTracker: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var authorizationStatus: CLAuthorizationStatus
    var lastCountryCode: String?
    var lastUpdated: Date?
    var lastError: String?
    var isMonitoring = false

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.distanceFilter = 10_000
        manager.pausesLocationUpdatesAutomatically = true
    }

    func requestPermission() { manager.requestAlwaysAuthorization() }

    func refreshAuthorization() { authorizationStatus = manager.authorizationStatus }

    func start() {
        guard authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse else {
            lastError = "Location access is unavailable. You can continue by adding trips manually."
            return
        }
        manager.startMonitoringSignificantLocationChanges()
        manager.requestLocation()
        isMonitoring = true
    }

    func stop() {
        manager.stopMonitoringSignificantLocationChanges()
        manager.stopUpdatingLocation()
        isMonitoring = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse { start() }
        else if authorizationStatus == .denied || authorizationStatus == .restricted { stop() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in
            do {
                guard let request = MKReverseGeocodingRequest(location: location),
                      let code = try await request.mapItems.first?.addressRepresentations?.__regionCode else {
                    self?.lastError = "Country detection returned no country for this location."
                    return
                }
                self?.lastCountryCode = code
                self?.lastUpdated = location.timestamp
                self?.lastError = nil
            } catch {
                self?.lastError = "Country detection could not be completed: \(error.localizedDescription)"
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code != .locationUnknown { lastError = error.localizedDescription }
    }
}

@Observable
final class PhotoRestorer {
    enum ScanState: Equatable { case idle, requesting, scanning, finished(Int), denied, failed(String) }
    var state: ScanState = .idle
    var authorizationStatus: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }

    @MainActor
    func scan(modelContext: ModelContext, existingTrips: [Trip]) async {
        state = .requesting
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { state = .denied; return }
        state = .scanning
        let assets = PHAsset.fetchAssets(with: .image, options: nil)
        var evidence: [(Date, CLLocation)] = []
        assets.enumerateObjects { asset, _, _ in
            if let date = asset.creationDate, let location = asset.location { evidence.append((date, location)) }
        }
        guard !evidence.isEmpty else { state = .finished(0); return }

        var mapped: [(Date, String)] = []
        for item in evidence.sorted(by: { $0.0 < $1.0 }) {
            do {
                if let request = MKReverseGeocodingRequest(location: item.1),
                   let code = try await request.mapItems.first?.addressRepresentations?.__regionCode {
                    mapped.append((item.0, code))
                }
            } catch { continue }
        }

        let calendar = DayCountingEngine.calendar()
        let grouped = Dictionary(grouping: mapped) { pair in
            "\(pair.1)|\(calendar.startOfDay(for: pair.0).timeIntervalSince1970)"
        }
        let dayEvidence = grouped.values.compactMap { values -> (Date, String, Int)? in
            guard let first = values.first else { return nil }
            return (calendar.startOfDay(for: first.0), first.1, values.count)
        }.sorted { $0.0 < $1.0 }

        var proposed: [(String, Date, Date, Int)] = []
        for day in dayEvidence {
            if let index = proposed.indices.last,
               proposed[index].0 == day.1,
               calendar.dateComponents([.day], from: proposed[index].2, to: day.0).day ?? 99 <= 2 {
                proposed[index].2 = day.0
                proposed[index].3 += day.2
            } else {
                proposed.append((day.1, day.0, day.0, day.2))
            }
        }

        var inserted = 0
        for proposal in proposed {
            let draft = Trip(countryCode: proposal.0, arrival: proposal.1, departure: proposal.2, source: .photo)
            if DayCountingEngine.overlaps(draft, trips: existingTrips).isEmpty {
                let confidence: ConfidenceLevel = proposal.3 >= 3 ? .high : .limited
                modelContext.insert(PhotoTripSuggestion(countryCode: proposal.0, arrival: proposal.1,
                                                        departure: proposal.2, confidence: confidence,
                                                        evidenceCount: proposal.3))
                inserted += 1
            }
        }
        try? modelContext.save()
        state = .finished(inserted)
    }
}

@Observable
final class AppServices {
    let preferences = AppPreferences()
    let location = LocationTracker()
    let photos = PhotoRestorer()
}

struct WidgetRuleSnapshot: Codable, Identifiable {
    var id: String
    var name: String
    var targetName: String
    var flag: String
    var used: Int
    var threshold: Int
    var remaining: Int
    var status: String
    var statusMessage: String
    var isFavorite: Bool
    var expectedLimitDate: Date?
}

struct WidgetSnapshot: Codable {
    var updatedAt: Date
    var currentCountryCode: String?
    var currentCountryName: String?
    var currentStayStart: Date?
    var currentStayDays: Int
    var countriesVisited: Int
    var tripCount: Int
    var totalTravelDays: Int
    var mostVisitedCountryName: String?
    var mostVisitedCountryDays: Int
    var uncertainDays: Int
    var latestUncertainDate: Date?
    var automaticTracking: Bool
    var locationAvailable: Bool
    var hideCountryWhenLocked: Bool
    var numericOnly: Bool
    var hideWarnings: Bool
    var genericLabels: Bool
    var showUncertainDays: Bool
    var showStatistics: Bool
    var rules: [WidgetRuleSnapshot]
    var monthDays: [WidgetDaySnapshot]
}

struct WidgetDaySnapshot: Codable, Identifiable {
    var date: Date
    var flags: [String]
    var uncertain: Bool
    var warning: Bool
    var id: Date { date }
}

enum WidgetSnapshotStore {
    static let suiteName = "group.com.bahaanajjar.CountryTracker"
    static let key = "widgetSnapshot"

    static func save(trips: [Trip], rules: [TrackingRule], regions: [CustomRegion], preferences: AppPreferences,
                     locationStatus: CLAuthorizationStatus, now: Date = .now) {
        let active = rules.filter { !$0.isPaused }.map { rule -> WidgetRuleSnapshot in
            let result = DayCountingEngine.result(for: rule, trips: trips, regions: regions, calculationDate: now)
            return WidgetRuleSnapshot(id: rule.id.uuidString, name: rule.name,
                                      targetName: CountryCatalog.name(for: rule.targetCode, customRegions: regions),
                                      flag: CountryCatalog.flag(for: rule.targetCode), used: result.usedDays,
                                      threshold: rule.threshold, remaining: result.remaining,
                                      status: result.status.rawValue, statusMessage: result.statusMessage,
                                      isFavorite: rule.isFavorite,
                                      expectedLimitDate: rule.goal == .maximum && result.status != .overstay
                                        ? DayCountingEngine.calendar().date(byAdding: .day, value: result.remaining, to: now) : nil)
        }.sorted { lhs, rhs in
            if lhs.status == RuleStatus.overstay.rawValue { return true }
            if rhs.status == RuleStatus.overstay.rawValue { return false }
            if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite }
            return lhs.remaining < rhs.remaining
        }
        let current = trips.filter { $0.isOngoing }.max(by: { $0.arrival < $1.arrival }) ?? trips.max(by: { $0.arrival < $1.arrival })
        let yearStart = DayCountingEngine.calendar().date(from: DayCountingEngine.calendar().dateComponents([.year], from: now)) ?? now
        let interval = DateInterval(start: yearStart, end: now)
        let clipped = trips.flatMap { DayCountingEngine.days(for: $0, clippedTo: interval, through: now) }
        let countryTotals = Dictionary(grouping: trips, by: \.countryCode).mapValues { countryTrips in
            Set(countryTrips.flatMap { DayCountingEngine.days(for: $0, clippedTo: interval, through: now) }).count
        }
        let mostVisited = countryTotals.max { lhs, rhs in lhs.value < rhs.value }
        let uncertainDates = trips.filter { $0.confidence.isUncertain || $0.type == .unknown }
            .flatMap { DayCountingEngine.days(for: $0, through: now) }
        let monthCalendar = DayCountingEngine.calendar()
        let monthStart = monthCalendar.date(from: monthCalendar.dateComponents([.year, .month], from: now)) ?? now
        let monthEnd = monthCalendar.date(byAdding: DateComponents(month: 1, day: -1), to: monthStart) ?? now
        let monthDays = (monthCalendar.range(of: .day, in: .month, for: monthStart) ?? 1..<2).compactMap { number -> WidgetDaySnapshot? in
            guard let date = monthCalendar.date(byAdding: .day, value: number - 1, to: monthStart) else { return nil }
            let matching = trips.filter { DayCountingEngine.days(for: $0, clippedTo: DateInterval(start: monthStart, end: monthEnd), through: now).contains(date) }
            let warning = active.contains { rule in
                guard rule.status == RuleStatus.overstay.rawValue || rule.status == RuleStatus.reached.rawValue else { return false }
                return matching.contains { $0.countryCode == current?.countryCode }
            }
            return WidgetDaySnapshot(date: date, flags: Array(Set(matching.map { CountryCatalog.flag(for: $0.countryCode) })).sorted(),
                                     uncertain: matching.contains { $0.confidence.isUncertain || $0.type == .unknown }, warning: warning)
        }
        let snapshot = WidgetSnapshot(updatedAt: now, currentCountryCode: current?.countryCode,
                                      currentCountryName: current.map { CountryCatalog.name(for: $0.countryCode) },
                                      currentStayStart: current?.arrival,
                                      currentStayDays: current.map { DayCountingEngine.days(for: $0, through: now).count } ?? 0,
                                      countriesVisited: Set(trips.filter { $0.arrival <= now }.map(\.countryCode)).count,
                                      tripCount: trips.count, totalTravelDays: Set(clipped).count,
                                      mostVisitedCountryName: mostVisited.map { CountryCatalog.name(for: $0.key) },
                                      mostVisitedCountryDays: mostVisited?.value ?? 0,
                                      uncertainDays: Set(uncertainDates).count, latestUncertainDate: uncertainDates.max(),
                                      automaticTracking: preferences.automaticTracking && !preferences.trackingPaused,
                                      locationAvailable: locationStatus == .authorizedAlways || locationStatus == .authorizedWhenInUse,
                                      hideCountryWhenLocked: preferences.hideCountryWhenLocked,
                                      numericOnly: preferences.numericWidgetsOnly, hideWarnings: preferences.hideLockWarnings,
                                      genericLabels: preferences.genericWidgetLabels,
                                      showUncertainDays: preferences.showWidgetUncertainDays,
                                      showStatistics: preferences.showWidgetStatistics,
                                      rules: active, monthDays: monthDays)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults(suiteName: suiteName)?.set(data, forKey: key)
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }
}
