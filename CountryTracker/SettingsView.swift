import CoreLocation
import Photos
import SwiftData
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @Query(sort: \TrackingRule.sortOrder) private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    @Query private var suggestions: [PhotoTripSuggestion]
    @State private var showRuleEditor = false
    @State private var confirmClearHistory = false
    @State private var confirmDeleteAll = false
    @State private var scanMessage: String?

    var body: some View {
        @Bindable var prefs = services.preferences
        NavigationStack {
            List {
                trackingSection(prefs: $prefs)
                historySection
                rulesSection
                preferencesSection(prefs: $prefs)
                privacySection(prefs: $prefs)
                widgetPrivacySection(prefs: $prefs)
                helpSection
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showRuleEditor) { RuleEditorView() }
            .confirmationDialog("Clear all travel history?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
                Button("Clear travel history", role: .destructive) { clearHistory() }
            } message: { Text("Trips and photo suggestions will be removed. Your rules and preferences remain. This cannot be undone.") }
            .confirmationDialog("Delete all personal information?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) { deleteAll() }
            } message: { Text("All trips, rules, custom regions, photo suggestions, residence/citizenship choices, and preferences will be deleted. Onboarding will be shown again.") }
            .onChange(of: scenePhase) { _, phase in if phase == .active { services.location.refreshAuthorization() } }
        }
    }

    @ViewBuilder private func trackingSection(prefs: Bindable<AppPreferences>) -> some View {
        Section("Tracking") {
            Toggle("Automatic country detection", isOn: prefs.automaticTracking)
                .onChange(of: services.preferences.automaticTracking) { _, enabled in
                    if enabled && !services.preferences.trackingPaused { services.location.requestPermission(); services.location.start() }
                    else { services.location.stop() }
                }
            Toggle("Pause tracking temporarily", isOn: prefs.trackingPaused)
                .onChange(of: services.preferences.trackingPaused) { _, paused in paused ? services.location.stop() : services.location.start() }
            LabeledContent("Tracking status", value: trackingStatus)
            LabeledContent("Location permission", value: locationPermission)
            Button("Request location access", systemImage: "location.fill") { services.location.requestPermission() }
            Button("Review uncertain days", systemImage: "questionmark.diamond") { router.showUncertainReview = true }
            Button("Rebuild from available evidence", systemImage: "arrow.clockwise") {
                if services.preferences.automaticTracking { services.location.start() }
                Task { await scanPhotos() }
            }
            if let error = services.location.lastError { Text(error).font(.footnote).foregroundStyle(.orange) }
        }
    }

    private var historySection: some View {
        Section("Travel history") {
            Button("Add trip manually", systemImage: "plus") { router.showAddTrip = true }
            Button("Restore history from photos", systemImage: "photo.on.rectangle") { Task { await scanPhotos() } }
            NavigationLink { PhotoSuggestionsView() } label: { LabeledContent("Review imported trips", value: "\(suggestions.count) pending") }
            NavigationLink("Find overlapping trips") { OverlapReviewView() }
            NavigationLink("Review missing dates") { MissingDatesView() }
            Button("Clear travel history", systemImage: "trash", role: .destructive) { confirmClearHistory = true }
            if let scanMessage { Text(scanMessage).font(.footnote).foregroundStyle(.secondary) }
        }
    }

    private var rulesSection: some View {
        Section("Rules") {
            NavigationLink { RuleManagementView() } label: { LabeledContent("Active and paused rules", value: "\(rules.count)") }
            Button("Add a new rule", systemImage: "plus") { showRuleEditor = true }
            NavigationLink { CustomRegionsView() } label: { LabeledContent("Manage custom regions", value: "\(regions.count)") }
        }
    }

    @ViewBuilder private func preferencesSection(prefs: Bindable<AppPreferences>) -> some View {
        Section("Preferences") {
            Picker("First day of week", selection: prefs.firstWeekday) {
                Text("Sunday").tag(1); Text("Monday").tag(2); Text("Saturday").tag(7)
            }
            Picker("Date format", selection: prefs.dateFormat) {
                Text("Aug 1, 2026").tag("Medium"); Text("01/08/2026").tag("Day first"); Text("2026-08-01").tag("ISO")
            }
            Toggle("24-hour time", isOn: prefs.use24HourTime)
            Picker("Home default period", selection: prefs.defaultFilterRaw) {
                ForEach(HomeDateFilter.allCases.filter { $0 != .custom }) { Text($0.rawValue).tag($0.rawValue) }
            }
            Stepper("Default warning: \(services.preferences.defaultWarningDays) days", value: prefs.defaultWarningDays, in: 1...60)
            Toggle("Show flags in calendar", isOn: prefs.showCalendarFlags)
        }
    }

    @ViewBuilder private func privacySection(prefs: Bindable<AppPreferences>) -> some View {
        Section("Privacy") {
            NavigationLink("How your information is used") { PrivacyExplanationView() }
            LabeledContent("Location permission", value: locationPermission)
            LabeledContent("Photo permission", value: photoPermission)
            Button("Open system permission settings", systemImage: "gear") {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            }
            Button("Run setup again", systemImage: "list.bullet.clipboard") { services.preferences.onboardingCompleted = false }
            Button("Delete all personal information", systemImage: "trash.fill", role: .destructive) { confirmDeleteAll = true }
        }
    }

    @ViewBuilder private func widgetPrivacySection(prefs: Bindable<AppPreferences>) -> some View {
        Section("Widget privacy") {
            Toggle("Hide country names while locked", isOn: prefs.hideCountryWhenLocked)
            Toggle("Show numerical counts only", isOn: prefs.numericWidgetsOnly)
            Toggle("Hide Lock Screen warnings", isOn: prefs.hideLockWarnings)
            Toggle("Use generic “Travel Rule” labels", isOn: prefs.genericWidgetLabels)
            Toggle("Show uncertain-day counts", isOn: prefs.showWidgetUncertainDays)
            Toggle("Show travel statistics", isOn: prefs.showWidgetStatistics)
            Text("Widgets update from the same saved trips and rule engine as the app.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var helpSection: some View {
        Section("Help") {
            NavigationLink("How automatic tracking works") { HelpArticleView(title: "Automatic Tracking", body: "With permission, CountryTracker receives occasional significant location changes and resolves them to a country. A border crossing closes the prior automatic stay and begins another. Missing or conflicting evidence is reviewable; a manual correction is never silently overwritten.") }
            NavigationLink("How day counting works") { HelpArticleView(title: "Day Counting", body: "Each rule counts unique calendar dates in its country or region. Arrival and departure, transit, uncertain evidence, fixed periods, and rolling windows follow that rule’s settings. Regional movements never duplicate a calendar day.") }
            NavigationLink("How rolling periods work") { HelpArticleView(title: "Rolling Periods", body: "A rolling rule looks backward a set number of calendar days from the selected calculation date. As time moves forward, old qualifying dates leave the window and new allowance can become available.") }
            NavigationLink("How photo restoration works") { HelpArticleView(title: "Photo Restoration", body: "The app groups dated, located photos into possible stays. These remain suggestions until you accept them. Photos without location are skipped and overlaps are never duplicated automatically.") }
            NavigationLink("How airport transit is handled") { HelpArticleView(title: "Flights and Transit", body: "Overflights are excluded. Airport connections are recorded as transit and counted only by rules configured to include them. If you left the airport or made a short visit, edit the trip type. Unclear flight evidence should remain marked for review.") }
            NavigationLink("Frequently asked questions") { FAQView() }
            Link("Contact support", destination: URL(string: "mailto:support@countrytracker.local")!)
            NavigationLink("Terms of use") { LegalTextView(title: "Terms of Use") }
            NavigationLink("Privacy policy") { PrivacyExplanationView() }
        }
    }

    private var trackingStatus: String {
        if !services.preferences.automaticTracking { return "Manual only" }
        if services.preferences.trackingPaused { return "Paused" }
        return services.location.isMonitoring ? "Active" : "Waiting for permission"
    }
    private var locationPermission: String {
        switch services.location.authorizationStatus {
        case .notDetermined: "Not requested"
        case .restricted: "Restricted"
        case .denied: "Denied"
        case .authorizedAlways: "Always allowed"
        case .authorizedWhenInUse: "While using app"
        @unknown default: "Unknown"
        }
    }
    private var photoPermission: String {
        switch services.photos.authorizationStatus {
        case .notDetermined: "Not requested"
        case .restricted: "Restricted"
        case .denied: "Denied"
        case .authorized: "Allowed"
        case .limited: "Limited"
        @unknown default: "Unknown"
        }
    }
    private func scanPhotos() async {
        await services.photos.scan(modelContext: modelContext, existingTrips: trips)
        switch services.photos.state {
        case .finished(let count): scanMessage = count == 0 ? "No new usable photo suggestions were found." : "Created \(count) suggestions for review."
        case .denied: scanMessage = "Photo access is denied. Manual travel features remain available."
        case .failed(let text): scanMessage = text
        default: break
        }
    }
    private func clearHistory() {
        trips.forEach(modelContext.delete); suggestions.forEach(modelContext.delete); try? modelContext.save()
    }
    private func deleteAll() {
        trips.forEach(modelContext.delete); rules.forEach(modelContext.delete); regions.forEach(modelContext.delete); suggestions.forEach(modelContext.delete)
        try? modelContext.save(); services.preferences.reset()
    }
}

struct RuleManagementView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TrackingRule.sortOrder) private var rules: [TrackingRule]
    @State private var editing: TrackingRule?
    var body: some View {
        List {
            if rules.isEmpty { EmptyActionView(icon: "gauge.with.dots.needle.0percent", title: "No tracking rules", message: "Add a rule from Settings or Home.", actionTitle: nil) }
            ForEach(rules) { rule in
                HStack {
                    Button { editing = rule } label: {
                        VStack(alignment: .leading) { Text(rule.name).foregroundStyle(.primary); Text(rule.isPaused ? "Paused" : rule.category.rawValue).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer(); Toggle("Active", isOn: Binding(get: { !rule.isPaused }, set: { rule.isPaused = !$0; try? modelContext.save() })).labelsHidden()
                }
            }.onMove { offsets, destination in
                var ordered = rules; ordered.move(fromOffsets: offsets, toOffset: destination)
                for (index, rule) in ordered.enumerated() { rule.sortOrder = index }
                try? modelContext.save()
            }
        }
        .navigationTitle("Tracking Rules").toolbar { EditButton() }
        .sheet(item: $editing) { RuleEditorView(rule: $0) }
    }
}

struct OverlapReviewView: View {
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    private var overlaps: [(Trip, Trip)] {
        var result: [(Trip, Trip)] = []
        for (index, trip) in trips.enumerated() {
            for other in trips.dropFirst(index + 1) where DayCountingEngine.overlaps(trip, trips: [other]).isEmpty == false { result.append((trip, other)) }
        }
        return result
    }
    var body: some View {
        List {
            if overlaps.isEmpty { EmptyActionView(icon: "checkmark.circle", title: "No overlaps", message: "Recorded trip ranges do not conflict.", actionTitle: nil) }
            ForEach(Array(overlaps.enumerated()), id: \.offset) { _, pair in
                Section("Conflict") {
                    NavigationLink { TripDetailView(trip: pair.0) } label: { TripCompactRow(trip: pair.0) }
                    NavigationLink { TripDetailView(trip: pair.1) } label: { TripCompactRow(trip: pair.1) }
                }
            }
        }.navigationTitle("Overlapping Trips")
    }
}

struct MissingDatesView: View {
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    private var missing: [Date] {
        guard let first = trips.first?.arrival else { return [] }
        let calendar = DayCountingEngine.calendar(); let end = calendar.startOfDay(for: .now)
        let known = Set(trips.flatMap { DayCountingEngine.days(for: $0) })
        var dates: [Date] = []; var day = calendar.startOfDay(for: first)
        while day <= end { if !known.contains(day) { dates.append(day) }; day = calendar.date(byAdding: .day, value: 1, to: day) ?? end.addingTimeInterval(1) }
        return dates
    }
    var body: some View {
        List {
            if missing.isEmpty { EmptyActionView(icon: "checkmark.seal", title: "No missing dates", message: "Every date since your first recorded trip has some travel evidence.", actionTitle: nil) }
            ForEach(missing, id: \.self) { date in NavigationLink(date.formattedDay()) { DayDetailView(date: date) } }
        }.navigationTitle("Missing Dates")
    }
}

struct PrivacyExplanationView: View {
    var body: some View {
        List {
            Label("No login, sign-up, account, social profile, or public travel activity.", systemImage: "person.crop.circle.badge.xmark")
            Label("Travel history and rule data are stored privately on this device and shared only with this app’s widgets.", systemImage: "iphone.gen3")
            Label("Location is used to infer a country when automatic tracking is enabled.", systemImage: "location")
            Label("Photo dates and locations are inspected only when you request restoration; proposed trips require confirmation.", systemImage: "photo")
            Label("You can revoke permissions or delete all personal information at any time.", systemImage: "trash")
        }.navigationTitle("Privacy")
    }
}

struct HelpArticleView: View {
    let title: String
    let bodyText: String
    init(title: String, body: String) { self.title = title; self.bodyText = body }
    var body: some View {
        ScrollView { Text(bodyText).font(.body).frame(maxWidth: .infinity, alignment: .leading).padding() }
            .navigationTitle(title)
    }
}

struct FAQView: View {
    var body: some View {
        List {
            Section("Can I use the app without permissions?") { Text("Yes. Every trip and rule can be managed manually.") }
            Section("Are uncertain days counted?") { Text("Only when that rule’s “include uncertain days” setting is enabled.") }
            Section("Does a simulation change my history?") { Text("No. It changes history only after you explicitly choose Save as real trip.") }
            Section("Does this replace legal advice?") { Text("No. Verify current official rules or consult a qualified professional.") }
        }.navigationTitle("FAQ")
    }
}

struct LegalTextView: View {
    let title: String
    var body: some View { ScrollView { Text("CountryTracker provides private travel-day calculations for informational purposes. Visa, immigration, tax, citizenship, and residency requirements vary and can change. You are responsible for verifying official requirements. The app does not provide legal or tax advice. You control and may delete locally stored travel information at any time.").padding() }.navigationTitle(title) }
}
