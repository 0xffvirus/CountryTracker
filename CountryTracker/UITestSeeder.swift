import Foundation
import SwiftData

@MainActor
enum UITestSeeder {
    static func seedIfRequested(context: ModelContext, trips: [Trip], rules: [TrackingRule]) {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-ui-testing"), arguments.contains("-ui-testing-seed"), trips.isEmpty, rules.isEmpty else { return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let schengenStart = calendar.date(byAdding: .day, value: -82, to: today) ?? today
        let ukStart = calendar.date(byAdding: .day, value: -130, to: today) ?? today
        let ukEnd = calendar.date(byAdding: .day, value: -100, to: today) ?? today
        context.insert(Trip(countryCode: "SE", arrival: schengenStart, departure: today, source: .manual, confidence: .confirmed))
        context.insert(Trip(countryCode: "GB", arrival: ukStart, departure: ukEnd, source: .manual, confidence: .confirmed))
        let transitDate = calendar.date(byAdding: .day, value: -160, to: today) ?? today
        context.insert(Trip(countryCode: "FR", arrival: transitDate, departure: transitDate,
                            type: .airportTransit, source: .manual, confidence: .review))
        context.insert(TrackingRule(name: "Schengen 90/180", targetCode: "SCHENGEN", category: .visitor,
                                    threshold: 90, period: .rolling, windowDays: 180, sortOrder: 0))
        context.insert(TrackingRule(name: "United Kingdom presence", targetCode: "GB", category: .citizenship,
                                    goal: .minimum, threshold: 183, period: .calendarYear, sortOrder: 1))
        try? context.save()
    }
}
