import Foundation
import SwiftData
import Testing
@testable import CountryTracker

@MainActor
struct CountryTrackerTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian); value.timeZone = TimeZone(secondsFromGMT: 0)!; return value
    }()

    private func date(_ value: String) -> Date {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withFullDate]
        return formatter.date(from: value)!
    }
    private func addDays(_ count: Int, to value: Date) -> Date { calendar.date(byAdding: .day, value: count, to: value)! }
    private func trip(_ code: String, _ start: String, days: Int, type: TripType = .normal,
                      confidence: ConfidenceLevel = .confirmed, excluded: [String] = []) -> Trip {
        let arrival = date(start)
        return Trip(countryCode: code, arrival: arrival, departure: addDays(days - 1, to: arrival), type: type,
                    confidence: confidence, excludedRuleIDs: excluded,
                    arrivalTimeZoneIdentifier: "GMT", departureTimeZoneIdentifier: "GMT")
    }
    private func schengenRule() -> TrackingRule {
        TrackingRule(name: "Schengen 90/180", targetCode: "SCHENGEN", category: .visitor,
                     threshold: 90, period: .rolling, windowDays: 180)
    }

    @Test("Schengen 83, 90, and 92-day scenarios have exact statuses")
    func schengenThresholdScenarios() {
        let rule = schengenRule()
        let result83 = DayCountingEngine.result(for: rule, trips: [trip("SE", "2026-01-01", days: 83)],
                                                calculationDate: date("2026-03-24"), calendar: calendar)
        #expect(result83.usedDays == 83); #expect(result83.remaining == 7); #expect(result83.status == .approaching)
        let result90 = DayCountingEngine.result(for: rule, trips: [trip("FR", "2026-01-01", days: 90)],
                                                calculationDate: date("2026-03-31"), calendar: calendar)
        #expect(result90.usedDays == 90); #expect(result90.remaining == 0); #expect(result90.status == .reached)
        let result92 = DayCountingEngine.result(for: rule, trips: [trip("DE", "2026-01-01", days: 92)],
                                                calculationDate: date("2026-04-02"), calendar: calendar)
        #expect(result92.usedDays == 92); #expect(result92.overBy == 2); #expect(result92.status == .overstay)
    }

    @Test("Schengen combines countries and never duplicates a regional calendar day")
    func regionalUniqueDays() {
        let rule = schengenRule()
        let trips = [trip("SE", "2026-05-01", days: 3), trip("FR", "2026-05-03", days: 3), trip("US", "2026-05-01", days: 10)]
        let result = DayCountingEngine.result(for: rule, trips: trips, calculationDate: date("2026-05-10"), calendar: calendar)
        #expect(result.usedDays == 5)
        #expect(result.countedDays.filter { $0.countryCodes.count == 2 }.count == 1)
    }

    @Test("Rolling days expire on the correct boundary")
    func rollingExpiry() {
        let rule = schengenRule(); let history = [trip("IT", "2026-01-01", days: 10)]
        let full = DayCountingEngine.result(for: rule, trips: history, calculationDate: date("2026-06-29"), calendar: calendar)
        let nine = DayCountingEngine.result(for: rule, trips: history, calculationDate: date("2026-06-30"), calendar: calendar)
        let one = DayCountingEngine.result(for: rule, trips: history, calculationDate: date("2026-07-08"), calendar: calendar)
        let zero = DayCountingEngine.result(for: rule, trips: history, calculationDate: date("2026-07-09"), calendar: calendar)
        #expect(full.usedDays == 10)
        #expect(nine.usedDays == 9)
        #expect(one.usedDays == 1)
        #expect(zero.usedDays == 0)
    }

    @Test("Planning a ten-day trip with seven available warns by three days")
    func planningOverage() {
        let rule = schengenRule(); let history = [trip("ES", "2026-01-01", days: 83)]
        let arrival = date("2026-03-25"), departure = date("2026-04-03")
        let result = TravelPlanner.simulate(countryCode: "PT", arrival: arrival, departure: departure,
                                            rule: rule, trips: history, regions: [], calendar: calendar)
        #expect(result.tripDays == 10)
        #expect(result.simulated.usedDays == 93)
        #expect(result.overBy == 3)
        #expect(result.limitDate == date("2026-03-31"))
    }

    @Test("Arrival, departure, same-day, ongoing, transit, overflight, uncertainty and exclusions")
    func dayCountingPolicies() {
        let rule = TrackingRule(name: "Policy", targetCode: "GB", category: .custom, threshold: 30,
                                period: .rolling, windowDays: 60, countsArrival: false, countsDeparture: false,
                                countsTransit: false, includesUncertain: false)
        let normal = trip("GB", "2026-04-01", days: 4)
        let sameDay = trip("GB", "2026-04-10", days: 1)
        let transit = trip("GB", "2026-04-11", days: 1, type: .airportTransit)
        let overflight = trip("GB", "2026-04-12", days: 1, type: .overflight)
        let uncertain = trip("GB", "2026-04-13", days: 1, confidence: .review)
        let excluded = trip("GB", "2026-04-14", days: 1, excluded: [rule.id.uuidString])
        let result = DayCountingEngine.result(for: rule, trips: [normal, sameDay, transit, overflight, uncertain, excluded],
                                              calculationDate: date("2026-04-20"), calendar: calendar)
        #expect(result.usedDays == 2)
        #expect(result.uncertainDays.count == 1)
        rule.countsArrival = true; rule.countsDeparture = true; rule.countsTransit = true; rule.includesUncertain = true
        let inclusive = DayCountingEngine.result(for: rule, trips: [normal, sameDay, transit, overflight, uncertain, excluded],
                                                 calculationDate: date("2026-04-20"), calendar: calendar)
        #expect(inclusive.usedDays == 7)
        let ongoing = Trip(countryCode: "GB", arrival: date("2026-04-18"), isOngoing: true,
                           arrivalTimeZoneIdentifier: "GMT", departureTimeZoneIdentifier: "GMT")
        #expect(DayCountingEngine.days(for: ongoing, through: date("2026-04-20"), calendar: calendar).count == 3)
    }

    @Test("Calendar-year and rolling 183-day rules distinguish maximum and minimum goals")
    func residencyThresholds() {
        let maximum = TrackingRule(name: "Tax", targetCode: "GB", category: .calendarTax,
                                   threshold: 183, period: .calendarYear)
        let days182 = trip("GB", "2025-09-01", days: 182)
        let dec31 = DayCountingEngine.result(for: maximum, trips: [days182], calculationDate: date("2025-12-31"), calendar: calendar)
        #expect(dec31.usedDays == 122)
        let currentYear = DayCountingEngine.result(for: maximum, trips: [days182], calculationDate: date("2026-03-01"), calendar: calendar)
        #expect(currentYear.usedDays == 60)
        let exact = trip("GB", "2024-01-01", days: 183)
        let leapResult = DayCountingEngine.result(for: maximum, trips: [exact], calculationDate: date("2024-07-01"), calendar: calendar)
        #expect(leapResult.usedDays == 183); #expect(leapResult.status == .reached)
        let exceeded = trip("GB", "2024-01-01", days: 184)
        #expect(DayCountingEngine.result(for: maximum, trips: [exceeded], calculationDate: date("2024-07-02"), calendar: calendar).status == .overstay)

        let minimum = TrackingRule(name: "Citizenship", targetCode: "GB", category: .citizenship, goal: .minimum,
                                   threshold: 183, period: .rolling, windowDays: 365)
        #expect(DayCountingEngine.result(for: minimum, trips: [trip("GB", "2026-01-01", days: 182)], calculationDate: date("2026-07-01"), calendar: calendar).status == .atRisk)
        #expect(DayCountingEngine.result(for: minimum, trips: [trip("GB", "2026-01-01", days: 183)], calculationDate: date("2026-07-02"), calendar: calendar).status == .completed)
    }

    @Test("Maximum absence counts days outside the target country")
    func maximumAbsence() {
        let rule = TrackingRule(name: "Absence", targetCode: "GB", category: .maximumAbsence,
                                threshold: 5, period: .rolling, windowDays: 30)
        let result = DayCountingEngine.result(for: rule, trips: [trip("GB", "2026-06-01", days: 10), trip("FR", "2026-06-11", days: 6)],
                                              calculationDate: date("2026-06-16"), calendar: calendar)
        #expect(result.usedDays == 6); #expect(result.status == .overstay)
    }

    @Test("Custom regions, fixed periods, edits, deletion, and minimum wording recalculate immediately")
    func customFixedAndMutations() {
        let region = CustomRegion(name: "Nordics", countryCodes: ["SE", "NO"])
        let rule = TrackingRule(name: "Nordic stay", targetCode: region.code, category: .custom,
                                threshold: 4, period: .fixed, fixedStart: date("2026-01-01"), fixedEnd: date("2026-01-31"))
        let sweden = trip("SE", "2026-01-01", days: 2)
        let norway = trip("NO", "2026-01-02", days: 2)
        let result = DayCountingEngine.result(for: rule, trips: [sweden, norway], regions: [region],
                                              calculationDate: date("2026-05-01"), calendar: calendar)
        #expect(result.usedDays == 3)
        sweden.countryCode = "US"
        #expect(DayCountingEngine.result(for: rule, trips: [sweden, norway], regions: [region],
                                         calculationDate: date("2026-05-01"), calendar: calendar).usedDays == 2)
        #expect(DayCountingEngine.result(for: rule, trips: [sweden], regions: [region],
                                         calculationDate: date("2026-05-01"), calendar: calendar).usedDays == 0)

        let minimum = TrackingRule(name: "Presence", targetCode: "GB", category: .minimumPresence,
                                   goal: .minimum, threshold: 30, period: .rolling, windowDays: 365,
                                   warningThresholds: [7, 3, 1, 0])
        let minimumResult = DayCountingEngine.result(for: minimum, trips: [trip("GB", "2026-01-01", days: 10)],
                                                     calculationDate: date("2026-02-01"), calendar: calendar)
        #expect(minimumResult.status == .safe)
        #expect(minimumResult.statusMessage == "20 days still needed")
    }

    @Test("Date and 24-hour preferences produce the selected display")
    func displayPreferences() {
        let suite = "CountryTrackerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        preferences.dateFormat = "ISO"
        preferences.use24HourTime = true
        let moment = Calendar.autoupdatingCurrent.date(from: DateComponents(year: 2026, month: 8, day: 1, hour: 17, minute: 5))!
        #expect(preferences.formattedDate(moment) == "2026-08-01")
        #expect(preferences.formattedDateTime(moment).contains("17:05"))
    }

    @Test("Time-zone identity keeps a local calendar date stable")
    func timeZoneStability() {
        let instant = ISO8601DateFormatter().date(from: "2026-01-02T00:30:00+14:00")!
        let value = Trip(countryCode: "KI", arrival: instant, departure: instant,
                         arrivalTimeZoneIdentifier: "Pacific/Kiritimati", departureTimeZoneIdentifier: "Pacific/Kiritimati")
        let days = DayCountingEngine.days(for: value, calendar: calendar)
        #expect(days == [date("2026-01-02")])
    }

    @Test("Statistics clip trips at the selected range")
    func statisticsClipping() {
        let trips = [trip("SE", "2026-01-01", days: 10), trip("FR", "2026-01-08", days: 5)]
        let stats = TravelStatistics.calculate(trips: trips, interval: .init(start: date("2026-01-05"), end: date("2026-01-10")), calendar: calendar)
        #expect(stats.countriesVisited == 2); #expect(stats.tripCount == 2); #expect(stats.totalTravelDays == 6)
        #expect(stats.countryDays["SE"] == 6); #expect(stats.countryDays["FR"] == 3)
    }

    @Test("Overlap detection handles contained, ongoing, and adjacent ranges")
    func conflictDetection() {
        let outer = trip("SE", "2026-01-01", days: 10)
        let inner = trip("FR", "2026-01-03", days: 2)
        #expect(DayCountingEngine.overlaps(inner, trips: [outer], calendar: calendar).count == 1)
        let ongoing = Trip(countryCode: "GB", arrival: date("2026-02-01"), isOngoing: true,
                           arrivalTimeZoneIdentifier: "GMT", departureTimeZoneIdentifier: "GMT")
        #expect(DayCountingEngine.overlaps(trip("US", "2026-03-01", days: 1), trips: [ongoing], calendar: calendar).count == 1)
        #expect(DayCountingEngine.overlaps(trip("US", "2026-01-11", days: 1), trips: [outer], calendar: calendar).isEmpty)
    }

    @Test("SwiftData persists trips, rules, regions, and photo suggestions")
    func persistence() throws {
        let schema = Schema([Trip.self, TrackingRule.self, CustomRegion.self, PhotoTripSuggestion.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let context = container.mainContext
        context.insert(trip("SE", "2026-01-01", days: 2)); context.insert(schengenRule())
        context.insert(CustomRegion(name: "Nordics", countryCodes: ["SE", "NO"]))
        context.insert(PhotoTripSuggestion(countryCode: "TH", arrival: date("2025-01-01"), departure: date("2025-01-03"), confidence: .likely, evidenceCount: 2))
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Trip>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<TrackingRule>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CustomRegion>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<PhotoTripSuggestion>()) == 1)
    }
}
