import Foundation

struct WidgetRuleSnapshot: Codable, Identifiable, Hashable {
    var id: String; var name: String; var targetName: String; var flag: String
    var used: Int; var threshold: Int; var remaining: Int; var status: String; var statusMessage: String; var isFavorite: Bool
    var expectedLimitDate: Date?
}
struct WidgetDaySnapshot: Codable, Identifiable {
    var date: Date; var flags: [String]; var uncertain: Bool; var warning: Bool; var id: Date { date }
}
struct WidgetSnapshot: Codable {
    var updatedAt: Date; var currentCountryCode: String?; var currentCountryName: String?; var currentStayStart: Date?
    var currentStayDays: Int; var countriesVisited: Int; var tripCount: Int; var totalTravelDays: Int
    var mostVisitedCountryName: String?; var mostVisitedCountryDays: Int
    var uncertainDays: Int; var latestUncertainDate: Date?; var automaticTracking: Bool; var locationAvailable: Bool
    var hideCountryWhenLocked: Bool; var numericOnly: Bool; var hideWarnings: Bool; var genericLabels: Bool
    var showUncertainDays: Bool; var showStatistics: Bool
    var rules: [WidgetRuleSnapshot]; var monthDays: [WidgetDaySnapshot]
}

enum SharedWidgetData {
    nonisolated static let suite = "group.com.bahaanajjar.CountryTracker"
    nonisolated static var snapshot: WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: suite)?.data(forKey: "widgetSnapshot") else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
