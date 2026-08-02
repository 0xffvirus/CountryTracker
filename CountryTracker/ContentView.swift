import SwiftData
import SwiftUI

enum AppTab: Hashable { case home, history, settings }

@Observable
final class AppRouter {
    var selectedTab: AppTab = .home
    var homePath = NavigationPath()
    var showAddTrip = false
    var showPlanner = false
    var showUncertainReview = false
    var historyMode: HistoryMode = .list

    func open(_ url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }
        switch url.host {
        case "rule":
            if let value = parts.first, let id = UUID(uuidString: value) {
                selectedTab = .home; homePath = NavigationPath(); homePath.append(id)
            }
        case "history": selectedTab = .history; historyMode = .calendar
        case "add-trip": showAddTrip = true
        case "plan": showPlanner = true
        case "review": showUncertainReview = true
        default: selectedTab = .home
        }
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @Query(sort: \TrackingRule.sortOrder) private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    @State private var services = AppServices()
    @State private var router = AppRouter()

    var body: some View {
        Group {
            if services.preferences.onboardingCompleted {
                mainTabs
            } else {
                OnboardingView()
            }
        }
        .environment(services)
        .environment(router)
        .onOpenURL { router.open($0) }
        .onChange(of: services.location.lastCountryCode) { _, code in
            guard let code else { return }
            recordAutomaticCountry(code)
        }
        .onChange(of: trips.map(\.lastModified)) { _, _ in refreshWidgets() }
        .onChange(of: rules.map { "\($0.id)-\($0.isPaused)-\($0.threshold)-\($0.sortOrder)" }) { _, _ in refreshWidgets() }
        .onChange(of: widgetPreferenceFingerprint) { _, _ in refreshWidgets() }
        .task {
            UITestSeeder.seedIfRequested(context: modelContext, trips: trips, rules: rules)
            if ProcessInfo.processInfo.arguments.contains("-ui-testing-open-add-trip") { router.showAddTrip = true }
            if services.preferences.automaticTracking && !services.preferences.trackingPaused { services.location.start() }
            refreshWidgets()
        }
        .sheet(isPresented: $router.showAddTrip) { TripEditorView() }
        .sheet(isPresented: $router.showPlanner) { TravelPlannerView() }
        .sheet(isPresented: $router.showUncertainReview) { UncertainDaysView() }
    }

    private var mainTabs: some View {
        TabView(selection: $router.selectedTab) {
            HomeView(path: $router.homePath)
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(AppTab.home)
            HistoryView(mode: $router.historyMode)
                .tabItem { Label("History", systemImage: "calendar") }
                .tag(AppTab.history)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(.blue)
    }

    private func recordAutomaticCountry(_ code: String) {
        guard services.preferences.automaticTracking && !services.preferences.trackingPaused else { return }
        let now = services.location.lastUpdated ?? .now
        let day = DayCountingEngine.canonicalDay(for: now, in: .autoupdatingCurrent)
        if let latestEvidence = trips.filter({ $0.source == .automatic }).map(\.lastModified).max(), now < latestEvidence {
            let uncertain = Trip(countryCode: code, arrival: now, departure: now, source: .automatic,
                                 confidence: .review, notes: "Device date or time moved backward; confirm this detected day.")
            modelContext.insert(uncertain); try? modelContext.save(); return
        }
        let manualConflict = trips.contains { trip in
            trip.source == .manual || trip.source == .corrected
                ? DayCountingEngine.days(for: trip, through: now).contains(day)
                : false
        }
        guard !manualConflict else { return }
        if let current = trips.filter({ $0.isOngoing }).max(by: { $0.arrival < $1.arrival }) {
            if current.countryCode == code { current.lastModified = now; try? modelContext.save(); return }
            current.isOngoing = false
            current.departure = now
            current.lastModified = now
        }
        let trip = Trip(countryCode: code, arrival: now, isOngoing: true, source: .automatic, confidence: .high)
        modelContext.insert(trip)
        try? modelContext.save()
    }

    private func refreshWidgets() {
        WidgetSnapshotStore.save(trips: trips, rules: rules, regions: regions,
                                 preferences: services.preferences,
                                 locationStatus: services.location.authorizationStatus)
    }

    private var widgetPreferenceFingerprint: String {
        let value = services.preferences
        return [value.hideCountryWhenLocked, value.numericWidgetsOnly, value.hideLockWarnings,
                value.genericWidgetLabels, value.showWidgetUncertainDays, value.showWidgetStatistics]
            .map(String.init).joined(separator: "-")
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Trip.self, TrackingRule.self, CustomRegion.self, PhotoTripSuggestion.self], inMemory: true)
}
