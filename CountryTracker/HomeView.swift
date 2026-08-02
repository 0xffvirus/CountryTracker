import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @Query(sort: \TrackingRule.sortOrder) private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    @Binding var path: NavigationPath
    @State private var filter: HomeDateFilter = .thisYear
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var customEnd = Date.now
    @State private var showCustomRange = false
    @State private var showRuleEditor = false

    private var selectedInterval: DateIntervalSelection {
        let calendar = DayCountingEngine.calendar(services.preferences.firstWeekday)
        let today = calendar.startOfDay(for: .now)
        switch filter {
        case .thisYear:
            return .init(start: calendar.date(from: calendar.dateComponents([.year], from: today)) ?? today, end: today)
        case .lastYear:
            let thisYear = calendar.date(from: calendar.dateComponents([.year], from: today)) ?? today
            let start = calendar.date(byAdding: .year, value: -1, to: thisYear) ?? thisYear
            return .init(start: start, end: calendar.date(byAdding: .day, value: -1, to: thisYear) ?? thisYear)
        case .sixMonths:
            return .init(start: calendar.date(byAdding: .month, value: -6, to: today) ?? today, end: today)
        case .custom:
            return .init(start: min(customStart, customEnd), end: max(customStart, customEnd))
        }
    }

    private var activeRules: [TrackingRule] { rules.filter { !$0.isPaused } }
    private var stats: TravelStatistics { TravelStatistics.calculate(trips: trips, interval: selectedInterval) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    dateFilters
                    if activeRules.isEmpty {
                        Card { EmptyActionView(icon: "gauge.with.dots.needle.0percent", title: "No active rules",
                                               message: "Add a visa, tax-residency, citizenship, or custom day-count rule.",
                                               actionTitle: "Add tracking rule") { showRuleEditor = true } }
                    } else {
                        ForEach(activeRules) { rule in
                            Button {
                                path.append(rule.id)
                            } label: {
                                RuleCard(rule: rule, result: DayCountingEngine.result(for: rule, trips: trips,
                                                                                     regions: regions, calculationDate: selectedInterval.end),
                                         regions: regions)
                            }.buttonStyle(.plain)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Open \(rule.name)")
                                .accessibilityIdentifier("ruleCard.\(rule.id.uuidString)")
                        }
                    }
                    if trips.isEmpty {
                        Card { EmptyActionView(icon: "airplane.departure", title: "No travel history yet",
                                               message: "Add a trip manually or restore suggestions from your photo library.",
                                               actionTitle: "Add your first trip") { router.showAddTrip = true } }
                    }
                    statisticsCard
                    topCountries
                    disclaimer
                }.padding()
            }
            .appBackground()
            .navigationTitle("CountryTracker")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { router.showPlanner = true } label: { Label("Plan a trip", systemImage: "airplane.circle") }
                    Menu {
                        Button("Add trip", systemImage: "plus") { router.showAddTrip = true }
                        Button("Add rule", systemImage: "gauge.with.dots.needle.50percent") { showRuleEditor = true }
                        Button("Review uncertain days", systemImage: "questionmark.diamond") { router.showUncertainReview = true }
                    } label: { Image(systemName: "plus.circle.fill") }
                    .accessibilityLabel("Add or review")
                    .accessibilityIdentifier("addMenu")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let rule = rules.first(where: { $0.id == id }) { RuleDetailView(rule: rule) }
                else { ContentUnavailableView("Rule unavailable", systemImage: "exclamationmark.triangle") }
            }
            .sheet(isPresented: $showCustomRange) { customRangeSheet }
            .sheet(isPresented: $showRuleEditor) { RuleEditorView() }
            .task {
                filter = HomeDateFilter(rawValue: services.preferences.defaultFilterRaw) ?? .thisYear
            }
        }
    }

    private var dateFilters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Period").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(HomeDateFilter.allCases) { option in
                        Button {
                            if option == .custom { showCustomRange = true }
                            filter = option
                        } label: {
                            VStack(spacing: 3) {
                                Text(option.rawValue).font(.subheadline.weight(.semibold))
                                Text(filterSubtitle(option)).font(.caption2)
                            }.padding(.horizontal, 14).padding(.vertical, 9)
                                .foregroundStyle(filter == option ? .white : .primary)
                                .background(filter == option ? Color.blue : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func filterSubtitle(_ value: HomeDateFilter) -> String {
        let calendar = Calendar.current
        switch value {
        case .thisYear: return String(calendar.component(.year, from: .now))
        case .lastYear: return String(calendar.component(.year, from: .now) - 1)
        case .sixMonths: return "Rolling"
        case .custom: return filter == .custom ? "\(customStart.formatted(.dateTime.month(.abbreviated).day()))–\(customEnd.formatted(.dateTime.month(.abbreviated).day()))" : "Choose dates"
        }
    }

    private var customRangeSheet: some View {
        NavigationStack {
            Form {
                DatePicker("Start", selection: $customStart, displayedComponents: .date)
                DatePicker("End", selection: $customEnd, in: customStart..., displayedComponents: .date)
            }
            .navigationTitle("Custom Date Range")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { filter = .custom; showCustomRange = false } }
            }
        }.presentationDetents([.medium])
    }

    private var statisticsCard: some View {
        Card {
            Text("Statistics").font(.headline)
            HStack(spacing: 12) {
                StatValue(value: "\(stats.countriesVisited)", label: "Countries")
                Divider()
                StatValue(value: "\(stats.tripCount)", label: "Trips")
                Divider()
                StatValue(value: "\(stats.totalTravelDays)", label: "Travel days")
            }.padding(.top, 8).frame(height: 72)
        }
    }

    @ViewBuilder private var topCountries: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Top countries").font(.headline)
            if stats.countryDays.isEmpty {
                Card { Text("No country totals are available for this period.").foregroundStyle(.secondary) }
            } else {
                Card {
                    ForEach(Array(stats.countryDays.sorted(by: { $0.value > $1.value }).prefix(6).enumerated()), id: \.element.key) { index, item in
                        NavigationLink {
                            CountrySummaryView(countryCode: item.key)
                        } label: {
                            HStack {
                                Text(CountryCatalog.flag(for: item.key)).font(.title2)
                                Text(CountryCatalog.name(for: item.key)).foregroundStyle(.primary)
                                Spacer()
                                Text("\(item.value) days").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }.padding(.vertical, 7)
                        }
                        if index < min(5, stats.countryDays.count - 1) { Divider() }
                    }
                }
            }
        }
    }

    private var disclaimer: some View {
        Text("Travel-day calculations are informational. Visa, immigration, tax, citizenship, and residency rules can vary and change; verify your situation with official authorities or a qualified professional.")
            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
    }
}

struct RuleCard: View {
    let rule: TrackingRule
    let result: RuleResult
    let regions: [CustomRegion]
    private var urgent: Bool { result.status == .overstay || result.status == .reached }
    var body: some View {
        Card {
            HStack(alignment: .top) {
                Text(CountryCatalog.flag(for: rule.targetCode)).font(.system(size: 34))
                    .accessibilityLabel(CountryCatalog.name(for: rule.targetCode, customRegions: regions))
                VStack(alignment: .leading, spacing: 3) {
                    Text(rule.name).font(.headline)
                    Text("\(CountryCatalog.name(for: rule.targetCode, customRegions: regions)) · \(rule.category.rawValue)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(); StatusPill(status: result.status)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(result.usedDays)").font(.system(size: 34, weight: .bold, design: .rounded))
                Text("of \(result.threshold) days").font(.headline).foregroundStyle(.secondary)
            }.padding(.top, 8)
            ProgressView(value: result.progress).tint(urgent ? .red : result.status == .approaching ? .orange : .blue)
                .accessibilityLabel("\(result.usedDays) of \(result.threshold) days")
            HStack {
                Text(result.statusMessage).font(.subheadline.weight(.medium)).foregroundStyle(urgent ? .red : .primary)
                Spacer()
                Text(rule.period == .rolling ? "Last \(rule.windowDays) days" : rule.period.rawValue)
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 4)
        }
    }
}

private struct StatValue: View {
    let value: String; let label: String
    var body: some View {
        VStack { Text(value).font(.title2.bold()); Text(label).font(.caption).foregroundStyle(.secondary) }
            .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

struct TravelStatistics {
    var countriesVisited: Int
    var tripCount: Int
    var totalTravelDays: Int
    var countryDays: [String: Int]

    static func calculate(trips: [Trip], interval: DateIntervalSelection, calendar: Calendar = DayCountingEngine.calendar()) -> TravelStatistics {
        let dateInterval = DateInterval(start: DayCountingEngine.canonicalDay(for: interval.start, in: .autoupdatingCurrent, calendar: calendar),
                                        end: DayCountingEngine.canonicalDay(for: interval.end, in: .autoupdatingCurrent, calendar: calendar))
        var dates = Set<Date>()
        var countryDates: [String: Set<Date>] = [:]
        var tripCount = 0
        for trip in trips where trip.type != .overflight {
            let days = DayCountingEngine.days(for: trip, clippedTo: dateInterval, through: interval.end, calendar: calendar)
            guard !days.isEmpty else { continue }
            tripCount += 1
            dates.formUnion(days)
            countryDates[trip.countryCode, default: []].formUnion(days)
        }
        return TravelStatistics(countriesVisited: countryDates.count, tripCount: tripCount, totalTravelDays: dates.count,
                                countryDays: countryDates.mapValues(\.count))
    }
}
