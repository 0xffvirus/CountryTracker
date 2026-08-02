import AppIntents
import SwiftUI
import WidgetKit

struct TravelEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let configuration: TravelWidgetIntent
}

struct TravelProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TravelEntry { TravelEntry(date: .now, snapshot: nil, configuration: TravelWidgetIntent()) }
    func snapshot(for configuration: TravelWidgetIntent, in context: Context) async -> TravelEntry {
        TravelEntry(date: .now, snapshot: SharedWidgetData.snapshot, configuration: configuration)
    }
    func timeline(for configuration: TravelWidgetIntent, in context: Context) async -> Timeline<TravelEntry> {
        let now = Date.now
        let nextMidnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 1), matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        return Timeline(entries: [TravelEntry(date: now, snapshot: SharedWidgetData.snapshot, configuration: configuration)], policy: .after(nextMidnight))
    }
}

private extension TravelEntry {
    var selectedRule: WidgetRuleSnapshot? {
        guard let snapshot else { return nil }
        if configuration.automaticUrgent,
           let urgent = snapshot.rules.first(where: { $0.status == "Over limit" || $0.status == "Limit reached" || $0.status == "Approaching limit" }) { return urgent }
        if let id = configuration.rule?.id, let selected = snapshot.rules.first(where: { $0.id == id }) { return selected }
        return snapshot.rules.first
    }
}

struct DashboardWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TravelEntry
    var body: some View {
        Group {
            switch family {
            case .accessoryInline: inline
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .systemSmall: small
            case .systemMedium: medium
            default: large
            }
        }
        .containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }
        .widgetURL(widgetURL)
    }

    @ViewBuilder private var small: some View {
        if let snapshot = entry.snapshot, let rule = entry.selectedRule {
            VStack(alignment: .leading, spacing: 7) {
                HStack { Text(rule.flag).font(.title); Spacer(); statusDot(rule.status) }
                Text(ruleLabel(snapshot, rule)).font(.headline).lineLimit(1).privacySensitive(snapshot.hideCountryWhenLocked)
                Text(entry.configuration.countDisplay == .used ? "\(rule.used) / \(rule.threshold)" : "\(rule.remaining) days left").font(.title2.bold()).minimumScaleFactor(0.7)
                ProgressView(value: Double(rule.used), total: Double(max(1, rule.threshold))).tint(statusColor(rule.status))
                Text(rule.statusMessage).font(.caption2).lineLimit(2)
                if let limit = rule.expectedLimitDate { Text("Limit \(limit, style: .date)").font(.caption2).foregroundStyle(.secondary) }
            }
        } else { emptyState }
    }

    @ViewBuilder private var medium: some View {
        if let snapshot = entry.snapshot, !snapshot.rules.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                HStack { Text("Travel compliance").font(.headline); Spacer(); Text(snapshot.updatedAt, style: .time).font(.caption2).foregroundStyle(.secondary) }
                ForEach(Array(snapshot.rules.prefix(3))) { rule in
                    Link(destination: URL(string: "countrytracker://rule/\(rule.id)")!) {
                        HStack(spacing: 7) {
                            Text(snapshot.numericOnly ? "" : rule.flag); Text(ruleLabel(snapshot, rule)).font(.caption.bold()).lineLimit(1).privacySensitive(snapshot.hideCountryWhenLocked)
                            Spacer(); Text("\(rule.used)/\(rule.threshold)").font(.caption.bold()); statusDot(rule.status)
                        }
                        ProgressView(value: Double(rule.used), total: Double(max(1, rule.threshold))).tint(statusColor(rule.status))
                    }.foregroundStyle(.primary)
                }
            }
        } else { emptyState }
    }

    @ViewBuilder private var large: some View {
        if let snapshot = entry.snapshot {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Current country").font(.caption).foregroundStyle(.secondary)
                        Text(snapshot.numericOnly ? "Current stay" : snapshot.currentCountryName.map { "\(snapshot.currentCountryCode.map(flag) ?? "") \($0)" } ?? "Location uncertain")
                            .font(.headline).privacySensitive(snapshot.hideCountryWhenLocked)
                        Text(snapshot.currentStayStart == nil ? "No confirmed current stay" : "Current stay: \(snapshot.currentStayDays) days").font(.caption)
                    }
                    Spacer(); Link(destination: URL(string: "countrytracker://add-trip")!) { Label("Add", systemImage: "plus.circle.fill") }.font(.caption.bold())
                }
                Divider()
                ForEach(Array(snapshot.rules.prefix(4))) { rule in
                    HStack { Text(snapshot.numericOnly ? "" : rule.flag); VStack(alignment: .leading) { Text(ruleLabel(snapshot, rule)).font(.caption.bold()); ProgressView(value: Double(rule.used), total: Double(max(1, rule.threshold))).tint(statusColor(rule.status)) }; Spacer(); Text("\(rule.used)/\(rule.threshold)").font(.caption.bold()) }
                }
                if snapshot.showStatistics {
                    Divider()
                    HStack { stat("\(snapshot.countriesVisited)", "Countries"); stat("\(snapshot.totalTravelDays)", "Travel days"); stat("\(snapshot.showUncertainDays ? snapshot.uncertainDays : snapshot.tripCount)", snapshot.showUncertainDays ? "To review" : "Trips") }
                }
                if let urgent = snapshot.rules.first(where: { $0.status == "Over limit" || $0.status == "Approaching limit" }) {
                    Label(snapshot.hideWarnings ? "Check travel status" : urgent.statusMessage, systemImage: "exclamationmark.triangle.fill").font(.caption.bold()).foregroundStyle(snapshot.hideWarnings ? Color.secondary : Color.red)
                }
            }
        } else { emptyState }
    }

    @ViewBuilder private var inline: some View {
        if let snapshot = entry.snapshot, let rule = entry.selectedRule {
            if rule.status == "Over limit" && !snapshot.hideWarnings { Text("\(ruleLabel(snapshot, rule)): \(max(0, rule.used-rule.threshold)) days over limit") }
            else { Text("\(ruleLabel(snapshot, rule)): \(rule.used) of \(rule.threshold) · \(rule.remaining) remaining") }
        } else { Text("Travel status unavailable") }
    }
    @ViewBuilder private var circular: some View {
        if let rule = entry.selectedRule {
            Gauge(value: Double(rule.used), in: 0...Double(max(1, rule.threshold))) { Text("Travel") } currentValueLabel: {
                Text(entry.configuration.countDisplay == .used ? "\(rule.used)" : "\(rule.remaining)").font(.headline)
            }.gaugeStyle(.accessoryCircularCapacity)
        } else { Image(systemName: "globe") }
    }
    @ViewBuilder private var rectangular: some View {
        if let snapshot = entry.snapshot, let rule = entry.selectedRule {
            VStack(alignment: .leading) {
                Text(snapshot.numericOnly ? "Travel Rule" : snapshot.genericLabels ? "Travel Rule" : "\(rule.flag) \(rule.targetName)").font(.headline).privacySensitive(snapshot.hideCountryWhenLocked)
                Text("\(rule.used) / \(rule.threshold) · \(rule.remaining) left")
                if !snapshot.hideWarnings { Text(rule.status).font(.caption) }
                if let limit = rule.expectedLimitDate { Text("Limit \(limit, style: .date)").font(.caption2) }
            }
        } else { Text("No active travel rule") }
    }

    private var emptyState: some View {
        VStack(spacing: 8) { Image(systemName: "globe").font(.title); Text("No travel data").font(.headline); Text("Add a trip or tracking rule in CountryTracker.").font(.caption).multilineTextAlignment(.center) }
    }
    private var widgetURL: URL? { entry.selectedRule.flatMap { URL(string: "countrytracker://rule/\($0.id)") } ?? URL(string: "countrytracker://add-trip") }
    private func statusColor(_ status: String) -> Color { status == "Over limit" || status == "Limit reached" ? .red : status == "Approaching limit" || status == "Requirement at risk" ? .orange : .blue }
    private func statusDot(_ status: String) -> some View { Circle().fill(statusColor(status)).frame(width: 8, height: 8).accessibilityLabel(status) }
    private func stat(_ value: String, _ label: String) -> some View { VStack { Text(value).font(.headline); Text(label).font(.caption2).foregroundStyle(.secondary) }.frame(maxWidth: .infinity) }
    private func flag(_ code: String) -> String { code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map(String.init).joined() }
    private func ruleLabel(_ snapshot: WidgetSnapshot, _ rule: WidgetRuleSnapshot) -> String {
        snapshot.numericOnly || snapshot.genericLabels ? "Travel Rule" : rule.targetName
    }
}

struct CurrentCountryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TravelEntry
    var body: some View {
        Group {
            if let value = entry.snapshot {
                if family == .accessoryInline { Text("\(value.numericOnly ? "Current stay" : (value.currentCountryName ?? "Country uncertain")) · \(value.currentStayDays)d") }
                else if family == .accessoryCircular { VStack { Text(value.currentCountryCode.map(flag) ?? "?"); Text("\(value.currentStayDays)d").font(.caption2) } }
                else { VStack(alignment: .leading, spacing: 6) { Text(value.numericOnly ? "🌍" : (value.currentCountryCode.map(flag) ?? "🌍")).font(.title); Text(value.numericOnly || value.genericLabels ? "Current country" : (value.currentCountryName ?? "Country uncertain")).font(.headline).privacySensitive(value.hideCountryWhenLocked); Text("Current stay: \(value.currentStayDays) days"); if let rule = entry.selectedRule { Text("\(rule.used)/\(rule.threshold) in \(value.genericLabels ? "rule" : rule.targetName)").font(.caption); if let limit = rule.expectedLimitDate { Text("Next limit: \(limit, style: .date)").font(.caption2) } }; if let start = value.currentStayStart { Text("Since \(start.formatted(date: .abbreviated, time: .omitted))").font(.caption) }; if !value.automaticTracking { Text("Automatic tracking off").font(.caption).foregroundStyle(.orange) } } }
            } else { Text("No confirmed country") }
        }.containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }.widgetURL(URL(string: "countrytracker://history"))
    }
    private func flag(_ code: String) -> String { code.uppercased().unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map(String.init).joined() }
}

struct StatisticsWidgetView: View {
    let entry: TravelEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Travel statistics").font(.headline)
            if let value = entry.snapshot {
                if value.showStatistics {
                    HStack { item(value.countriesVisited, "Countries"); item(value.tripCount, "Trips"); item(value.totalTravelDays, "Days") }
                    if let country = value.mostVisitedCountryName { Text("Most visited: \(value.numericOnly ? "Country" : country) · \(value.mostVisitedCountryDays) days").font(.caption) }
                    Text("Current year · Updated \(value.updatedAt.formatted(date: .omitted, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
                } else { Text("Statistics hidden in CountryTracker settings").font(.caption).foregroundStyle(.secondary) }
            } else { Text("No travel history").foregroundStyle(.secondary) }
        }.containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }.widgetURL(URL(string: "countrytracker://history"))
    }
    private func item(_ number: Int, _ label: String) -> some View { VStack { Text("\(number)").font(.title2.bold()); Text(label).font(.caption2) }.frame(maxWidth: .infinity) }
}

struct CalendarWidgetView: View {
    let entry: TravelEntry
    var body: some View {
        VStack(spacing: 5) {
            Text(Date.now.formatted(.dateTime.month(.wide).year())).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 2) {
                ForEach(Calendar.current.veryShortWeekdaySymbols, id: \.self) { Text($0).font(.caption2.bold()).foregroundStyle(.secondary) }
                ForEach(Array(monthCells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        VStack(spacing: 0) { Text("\(Calendar.current.component(.day, from: day.date))").font(.caption2); Text(day.uncertain ? "?" : day.warning ? "!" : (day.flags.first ?? " ")).font(.caption2).foregroundStyle(day.warning ? .red : day.uncertain ? .orange : .primary) }
                            .frame(maxWidth: .infinity).background(Calendar.current.isDateInToday(day.date) ? Color.blue.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 4))
                    } else { Color.clear.frame(height: 22) }
                }
            }
        }.containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }.widgetURL(URL(string: "countrytracker://history/calendar"))
    }
    private var monthCells: [WidgetDaySnapshot?] {
        guard let days = entry.snapshot?.monthDays, let first = days.first else { return [] }
        let prefix = Calendar.current.component(.weekday, from: first.date) - 1
        return Array(repeating: nil, count: prefix) + days.map(Optional.some)
    }
}

struct UncertainWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TravelEntry
    var body: some View {
        Group {
            if let value = entry.snapshot {
                if !value.showUncertainDays { Text("Review count hidden") }
                else if family == .accessoryInline { Text(value.uncertainDays == 0 ? "Travel history fully reviewed" : "\(value.uncertainDays) travel days to review") }
                else if family == .accessoryCircular { VStack { Image(systemName: value.uncertainDays == 0 ? "checkmark" : "questionmark"); Text("\(value.uncertainDays)") } }
                else { VStack(alignment: .leading, spacing: 8) { Image(systemName: value.uncertainDays == 0 ? "checkmark.seal.fill" : "questionmark.diamond.fill").font(.title).foregroundStyle(value.uncertainDays == 0 ? .green : .orange); Text(value.uncertainDays == 0 ? "Fully reviewed" : "\(value.uncertainDays) days to review").font(.headline); if let latest = value.latestUncertainDate { Text("Most recent: \(latest.formatted(date: .abbreviated, time: .omitted))").font(.caption) } } }
            } else { Text("No travel history") }
        }.containerBackground(for: .widget) { Color(uiColor: .secondarySystemBackground) }.widgetURL(URL(string: "countrytracker://review"))
    }
}

struct CountryTrackerDashboardWidget: Widget {
    let kind = "CountryTrackerDashboard"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TravelWidgetIntent.self, provider: TravelProvider()) { DashboardWidgetView(entry: $0) }
            .configurationDisplayName("Travel Compliance").description("One rule, several urgent rules, or a complete travel overview.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
struct CurrentCountryWidget: Widget {
    let kind = "CountryTrackerCurrentCountry"
    var body: some WidgetConfiguration { AppIntentConfiguration(kind: kind, intent: TravelWidgetIntent.self, provider: TravelProvider()) { CurrentCountryWidgetView(entry: $0) }.configurationDisplayName("Current Country").description("Current stay and most recently confirmed country.").supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]) }
}
struct UpcomingLimitWidget: Widget {
    let kind = "CountryTrackerUpcomingLimit"
    var body: some WidgetConfiguration { AppIntentConfiguration(kind: kind, intent: TravelWidgetIntent.self, provider: TravelProvider()) { DashboardWidgetView(entry: $0) }.configurationDisplayName("Upcoming Limit").description("The most urgent or selected travel rule.").supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]) }
}
struct TravelStatisticsWidget: Widget {
    let kind = "CountryTrackerStatistics"
    var body: some WidgetConfiguration { AppIntentConfiguration(kind: kind, intent: TravelWidgetIntent.self, provider: TravelProvider()) { StatisticsWidgetView(entry: $0) }.configurationDisplayName("Travel Statistics").description("Countries, trips, and travel days this year.").supportedFamilies([.systemSmall, .systemMedium]) }
}
struct TravelCalendarWidget: Widget {
    let kind = "CountryTrackerCalendar"
    var body: some WidgetConfiguration { AppIntentConfiguration(kind: kind, intent: TravelWidgetIntent.self, provider: TravelProvider()) { CalendarWidgetView(entry: $0) }.configurationDisplayName("Travel Calendar").description("A compact calendar with travel and review indicators.").supportedFamilies([.systemMedium]) }
}
struct UncertainDaysWidget: Widget {
    let kind = "CountryTrackerUncertain"
    var body: some WidgetConfiguration { AppIntentConfiguration(kind: kind, intent: TravelWidgetIntent.self, provider: TravelProvider()) { UncertainWidgetView(entry: $0) }.configurationDisplayName("Uncertain Days").description("Review days with incomplete or conflicting evidence.").supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]) }
}

@main
struct CountryTrackerWidgetBundle: WidgetBundle {
    var body: some Widget { CountryTrackerDashboardWidget(); CurrentCountryWidget(); UpcomingLimitWidget(); TravelStatisticsWidget(); TravelCalendarWidget(); UncertainDaysWidget() }
}
