import AppIntents
import Foundation

struct WidgetRuleEntity: AppEntity, Hashable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Tracking Rule")
    static let defaultQuery = WidgetRuleQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct WidgetRuleQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetRuleEntity] {
        (SharedWidgetData.snapshot?.rules ?? []).filter { identifiers.contains($0.id) }.map { .init(id: $0.id, name: $0.name) }
    }
    func suggestedEntities() async throws -> [WidgetRuleEntity] {
        (SharedWidgetData.snapshot?.rules ?? []).map { .init(id: $0.id, name: $0.name) }
    }
    func defaultResult() async -> WidgetRuleEntity? {
        SharedWidgetData.snapshot?.rules.first.map { .init(id: $0.id, name: $0.name) }
    }
}

enum CountDisplay: String, AppEnum {
    case used, remaining
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Day Count")
    static let caseDisplayRepresentations: [CountDisplay: DisplayRepresentation] = [
        .used: "Days used", .remaining: "Days remaining"
    ]
}

enum WidgetDatePeriod: String, AppEnum {
    case rulePeriod, currentYear
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Date Period")
    static let caseDisplayRepresentations: [WidgetDatePeriod: DisplayRepresentation] = [
        .rulePeriod: "Rule calculation period", .currentYear: "Current year"
    ]
}

struct TravelWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Travel Status"
    static let description = IntentDescription("Choose the rule and privacy-aware information shown by this widget.")

    @Parameter(title: "Tracking Rule") var rule: WidgetRuleEntity?
    @Parameter(title: "Display", default: .used) var countDisplay: CountDisplay
    @Parameter(title: "Date Period", default: .rulePeriod) var datePeriod: WidgetDatePeriod
    @Parameter(title: "Automatically show urgent rule", default: true) var automaticUrgent: Bool
    @Parameter(title: "Show statistics", default: true) var showStatistics: Bool
    @Parameter(title: "Show uncertain days", default: true) var showUncertain: Bool
}
