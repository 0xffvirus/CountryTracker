import Foundation

struct CountedDay: Identifiable, Hashable {
    let date: Date
    let countryCodes: [String]
    let tripIDs: [UUID]
    let isUncertain: Bool
    let explanation: String
    var id: Date { date }
}

struct RuleResult {
    let ruleID: UUID
    let goal: RuleGoal
    let usedDays: Int
    let threshold: Int
    let periodStart: Date
    let periodEnd: Date
    let countedDays: [CountedDay]
    let excludedDays: [CountedDay]
    let uncertainDays: [CountedDay]
    let status: RuleStatus

    var remaining: Int { max(0, threshold - usedDays) }
    var overBy: Int { max(0, usedDays - threshold) }
    var progress: Double { threshold > 0 ? min(Double(usedDays) / Double(threshold), 1) : 0 }

    var statusMessage: String {
        switch status {
        case .safe:
            return goal == .minimum ? "\(remaining) days still needed" : "\(remaining) days remaining"
        case .approaching:
            return "\(remaining) days remaining · approaching limit"
        case .reached:
            return "Limit reached"
        case .overstay:
            return "\(overBy) \(overBy == 1 ? "day" : "days") over the limit"
        case .completed:
            return "Requirement completed"
        case .atRisk:
            return "\(remaining) days still needed · requirement at risk"
        case .insufficient:
            return "More location evidence is needed"
        case .paused:
            return "Tracking paused"
        case .empty:
            return "No travel history available"
        }
    }
}

enum DayCountingEngine {
    static func calendar(_ firstWeekday: Int = 2) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    static func period(for rule: TrackingRule, on calculationDate: Date, calendar: Calendar = calendar()) -> DateInterval {
        let end = canonicalDay(for: calculationDate, in: .autoupdatingCurrent, calendar: calendar)
        switch rule.period {
        case .rolling:
            let start = calendar.date(byAdding: .day, value: -(max(1, rule.windowDays) - 1), to: end) ?? end
            return DateInterval(start: start, end: end)
        case .calendarYear:
            let start = calendar.date(from: calendar.dateComponents([.year], from: end)) ?? end
            let yearEnd = calendar.date(byAdding: DateComponents(year: 1, day: -1), to: start) ?? end
            return DateInterval(start: start, end: min(end, yearEnd))
        case .fixed:
            return DateInterval(start: canonicalDay(for: rule.fixedStart ?? end, in: .autoupdatingCurrent, calendar: calendar),
                                end: canonicalDay(for: rule.fixedEnd ?? end, in: .autoupdatingCurrent, calendar: calendar))
        }
    }

    static func result(for rule: TrackingRule, trips: [Trip], regions: [CustomRegion] = [],
                       calculationDate: Date = .now, calendar: Calendar = calendar()) -> RuleResult {
        let window = period(for: rule, on: calculationDate, calendar: calendar)
        if rule.isPaused {
            return RuleResult(ruleID: rule.id, goal: rule.goal, usedDays: 0, threshold: rule.threshold,
                              periodStart: window.start, periodEnd: window.end, countedDays: [], excludedDays: [],
                              uncertainDays: [], status: .paused)
        }

        var included: [Date: (countries: Set<String>, trips: Set<UUID>, uncertain: Bool)] = [:]
        var excluded: [Date: (countries: Set<String>, trips: Set<UUID>, uncertain: Bool)] = [:]
        var uncertain: [Date: (countries: Set<String>, trips: Set<UUID>, uncertain: Bool)] = [:]

        for trip in trips {
            let arrivalZone = TimeZone(identifier: trip.arrivalTimeZoneIdentifier) ?? .autoupdatingCurrent
            let departureZone = TimeZone(identifier: trip.departureTimeZoneIdentifier) ?? arrivalZone
            let tripEnd = canonicalDay(for: trip.isOngoing ? calculationDate : (trip.departure ?? trip.arrival), in: trip.isOngoing ? .autoupdatingCurrent : departureZone, calendar: calendar)
            let tripStart = canonicalDay(for: trip.arrival, in: arrivalZone, calendar: calendar)
            guard tripEnd >= tripStart else { continue }
            var day = tripStart
            var index = 0
            let total = max(1, (calendar.dateComponents([.day], from: tripStart, to: tripEnd).day ?? 0) + 1)
            while day <= tripEnd {
                defer { day = calendar.date(byAdding: .day, value: 1, to: day) ?? tripEnd.addingTimeInterval(86_400); index += 1 }
                guard day >= window.start && day <= window.end else { continue }
                let matches = CountryCatalog.contains(countryCode: trip.countryCode, targetCode: rule.targetCode, customRegions: regions)
                let qualifiesByTarget = rule.category == .maximumAbsence ? !matches : matches
                let boundaryExcluded = (index == 0 && !rule.countsArrival) || (index == total - 1 && !rule.countsDeparture)
                let typeExcluded = trip.type == .overflight || (trip.type == .airportTransit && !rule.countsTransit)
                let manualExcluded = trip.excludedRuleIDs.contains(rule.id.uuidString)
                let evidenceUncertain = trip.confidence.isUncertain || trip.type == .unknown
                let shouldCount = qualifiesByTarget && !boundaryExcluded && !typeExcluded && !manualExcluded && (!evidenceUncertain || rule.includesUncertain)
                if evidenceUncertain { merge(day: day, trip: trip, into: &uncertain) }
                if shouldCount { merge(day: day, trip: trip, into: &included) }
                else if qualifiesByTarget { merge(day: day, trip: trip, into: &excluded) }
            }
        }

        let counted = makeDays(included, explanation: "Counted because this date is inside the rule window and matches the rule's country or region.")
        let excludedDays = makeDays(excluded, explanation: "Excluded by trip type, boundary-day settings, evidence policy, or a manual rule exclusion.")
        let uncertainDays = makeDays(uncertain, explanation: "Location evidence is incomplete or conflicting and may need review.")
        let used = counted.count
        let status = status(for: rule, used: used, hasTrips: !trips.isEmpty, uncertain: uncertainDays.count)
        return RuleResult(ruleID: rule.id, goal: rule.goal, usedDays: used, threshold: rule.threshold,
                          periodStart: window.start, periodEnd: window.end, countedDays: counted,
                          excludedDays: excludedDays, uncertainDays: uncertainDays, status: status)
    }

    private static func merge(day: Date, trip: Trip,
                              into values: inout [Date: (countries: Set<String>, trips: Set<UUID>, uncertain: Bool)]) {
        var value = values[day] ?? ([], [], false)
        value.countries.insert(trip.countryCode)
        value.trips.insert(trip.id)
        value.uncertain = value.uncertain || trip.confidence.isUncertain
        values[day] = value
    }

    private static func makeDays(_ values: [Date: (countries: Set<String>, trips: Set<UUID>, uncertain: Bool)],
                                 explanation: String) -> [CountedDay] {
        values.map { date, value in
            CountedDay(date: date, countryCodes: value.countries.sorted(), tripIDs: value.trips.sorted { $0.uuidString < $1.uuidString },
                       isUncertain: value.uncertain, explanation: explanation)
        }.sorted { $0.date < $1.date }
    }

    private static func status(for rule: TrackingRule, used: Int, hasTrips: Bool, uncertain: Int) -> RuleStatus {
        if !hasTrips { return .empty }
        if uncertain > 0 && used == 0 { return .insufficient }
        if rule.goal == .minimum {
            if used >= rule.threshold { return .completed }
            return rule.warningThresholds.contains(where: { rule.threshold - used <= $0 }) ? .atRisk : .safe
        }
        if used > rule.threshold { return .overstay }
        if used == rule.threshold { return .reached }
        let remaining = rule.threshold - used
        let warning = rule.warningThresholds.filter { $0 >= 0 }.max { lhs, rhs in
            let lhsApplies = lhs >= remaining
            let rhsApplies = rhs >= remaining
            return lhsApplies && !rhsApplies
        }
        if rule.warningThresholds.contains(where: { remaining <= $0 }) || warning != nil { return .approaching }
        return .safe
    }

    static func days(for trip: Trip, clippedTo interval: DateInterval? = nil,
                     through calculationDate: Date = .now, calendar: Calendar = calendar()) -> [Date] {
        let arrivalZone = TimeZone(identifier: trip.arrivalTimeZoneIdentifier) ?? .autoupdatingCurrent
        let departureZone = TimeZone(identifier: trip.departureTimeZoneIdentifier) ?? arrivalZone
        let start = canonicalDay(for: trip.arrival, in: arrivalZone, calendar: calendar)
        let end = canonicalDay(for: trip.isOngoing ? calculationDate : (trip.departure ?? trip.arrival), in: trip.isOngoing ? .autoupdatingCurrent : departureZone, calendar: calendar)
        guard end >= start else { return [] }
        var result: [Date] = []
        var day = start
        while day <= end {
            if interval == nil || (day >= interval!.start && day <= interval!.end) { result.append(day) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    static func canonicalDay(for date: Date, in timeZone: TimeZone, calendar: Calendar = calendar()) -> Date {
        var source = Calendar(identifier: .gregorian)
        source.timeZone = timeZone
        let components = source.dateComponents([.year, .month, .day], from: date)
        return calendar.date(from: components) ?? calendar.startOfDay(for: date)
    }

    static func overlaps(_ candidate: Trip, trips: [Trip], ignoringID: UUID? = nil,
                         calendar: Calendar = calendar()) -> [Trip] {
        let candidateEnd = candidate.isOngoing ? Date.distantFuture : (candidate.departure ?? candidate.arrival)
        return trips.filter { trip in
            guard trip.id != ignoringID else { return false }
            let end = trip.isOngoing ? Date.distantFuture : (trip.departure ?? trip.arrival)
            return candidate.arrival <= end && trip.arrival <= candidateEnd
        }
    }
}

struct PlanningResult {
    let base: RuleResult
    let simulated: RuleResult
    let tripDays: Int
    let limitDate: Date?
    let earliestSaferArrival: Date?
    var exceeds: Bool { simulated.status == .overstay }
    var overBy: Int { simulated.overBy }
}

enum TravelPlanner {
    static func simulate(countryCode: String, arrival: Date, departure: Date, rule: TrackingRule,
                         trips: [Trip], regions: [CustomRegion], calendar: Calendar = DayCountingEngine.calendar()) -> PlanningResult {
        let base = DayCountingEngine.result(for: rule, trips: trips, regions: regions, calculationDate: departure, calendar: calendar)
        let simulatedTrip = Trip(countryCode: countryCode, arrival: arrival, departure: departure)
        let simulated = DayCountingEngine.result(for: rule, trips: trips + [simulatedTrip], regions: regions,
                                                 calculationDate: departure, calendar: calendar)
        let tripDays = DayCountingEngine.days(for: simulatedTrip, calendar: calendar).count
        var limitDate: Date?
        if rule.goal == .maximum {
            var day = calendar.startOfDay(for: arrival)
            while day <= departure {
                let partial = Trip(countryCode: countryCode, arrival: arrival, departure: day)
                let result = DayCountingEngine.result(for: rule, trips: trips + [partial], regions: regions,
                                                      calculationDate: day, calendar: calendar)
                if result.usedDays >= rule.threshold { limitDate = day; break }
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? departure.addingTimeInterval(1)
            }
        }
        var safer: Date?
        if simulated.status == .overstay {
            for offset in 1...max(730, rule.windowDays * 2) {
                guard let shiftedArrival = calendar.date(byAdding: .day, value: offset, to: arrival),
                      let shiftedDeparture = calendar.date(byAdding: .day, value: offset, to: departure) else { break }
                let shifted = Trip(countryCode: countryCode, arrival: shiftedArrival, departure: shiftedDeparture)
                let result = DayCountingEngine.result(for: rule, trips: trips + [shifted], regions: regions,
                                                      calculationDate: shiftedDeparture, calendar: calendar)
                if result.usedDays <= rule.threshold { safer = shiftedArrival; break }
            }
        }
        return PlanningResult(base: base, simulated: simulated, tripDays: tripDays,
                              limitDate: limitDate, earliestSaferArrival: safer)
    }
}
