import SwiftData
import SwiftUI

struct RuleDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @Query private var regions: [CustomRegion]
    let rule: TrackingRule
    @State private var calculationDate = Date.now
    @State private var showEditor = false
    @State private var confirmDelete = false

    private var result: RuleResult {
        DayCountingEngine.result(for: rule, trips: trips, regions: regions, calculationDate: calculationDate)
    }
    private var includedTrips: [Trip] {
        let ids = Set(result.countedDays.flatMap(\.tripIDs))
        return trips.filter { ids.contains($0.id) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(CountryCatalog.flag(for: rule.targetCode)).font(.system(size: 42))
                        VStack(alignment: .leading) {
                            Text(CountryCatalog.name(for: rule.targetCode, customRegions: regions)).font(.title3.bold())
                            Text(rule.category.rawValue).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(); StatusPill(status: result.status)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(result.usedDays)").font(.system(size: 42, weight: .bold, design: .rounded))
                        Text("of \(result.threshold) days").foregroundStyle(.secondary)
                    }
                    ProgressView(value: result.progress).tint(result.status == .overstay ? .red : .blue)
                    Text(result.statusMessage).font(.headline)
                }.padding(.vertical, 8)
            }
            Section("Calculation") {
                DatePicker("Calculate on", selection: $calculationDate, displayedComponents: .date)
                LabeledContent("Window", value: "\(result.periodStart.formattedDay()) – \(result.periodEnd.formattedDay())")
                LabeledContent("Period", value: rule.period == .rolling ? "Most recent \(rule.windowDays) days" : rule.period.rawValue)
                LabeledContent("Goal", value: rule.goal.rawValue)
                LabeledContent("Arrival / departure", value: "\(rule.countsArrival ? "Count" : "Exclude") / \(rule.countsDeparture ? "Count" : "Exclude")")
                Text(explanation).font(.footnote).foregroundStyle(.secondary)
            }
            Section("Included trips (\(includedTrips.count))") {
                if includedTrips.isEmpty { Text("No trips contribute in this calculation window.").foregroundStyle(.secondary) }
                ForEach(includedTrips) { trip in NavigationLink { TripDetailView(trip: trip) } label: { TripCompactRow(trip: trip) } }
            }
            Section("Included days (\(result.countedDays.count))") {
                if result.countedDays.isEmpty { Text("No qualifying days.").foregroundStyle(.secondary) }
                ForEach(result.countedDays) { day in
                    NavigationLink { DayDetailView(date: day.date) } label: {
                        HStack {
                            Text(day.date.formatted(date: .abbreviated, time: .omitted))
                            Spacer(); Text(day.countryCodes.map { CountryCatalog.flag(for: $0) }.joined(separator: " "))
                            if day.isUncertain { Image(systemName: "questionmark.diamond.fill").foregroundStyle(.orange) }
                        }
                    }
                }
            }
            Section("Excluded & uncertain") {
                LabeledContent("Excluded days", value: "\(result.excludedDays.count)")
                LabeledContent("Uncertain days", value: "\(result.uncertainDays.count)")
                ForEach(result.uncertainDays.prefix(20)) { day in
                    NavigationLink(day.date.formattedDay()) { DayDetailView(date: day.date) }
                }
            }
            Section {
                Button(rule.isPaused ? "Resume rule" : "Pause rule", systemImage: rule.isPaused ? "play.fill" : "pause.fill") {
                    rule.isPaused.toggle(); try? modelContext.save()
                }
                Button("Duplicate rule", systemImage: "plus.square.on.square") { duplicateRule() }
                Button("Delete rule", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(rule.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Edit") { showEditor = true } } }
        .sheet(isPresented: $showEditor) { RuleEditorView(rule: rule) }
        .confirmationDialog("Delete \(rule.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete rule", role: .destructive) { modelContext.delete(rule); try? modelContext.save(); dismiss() }
        } message: { Text("Trips will remain in your history, but this calculation will be removed.") }
    }

    private var explanation: String {
        let target = CountryCatalog.name(for: rule.targetCode, customRegions: regions)
        let boundary = "\(rule.countsArrival ? "Arrival" : "Arrival is not") and \(rule.countsDeparture ? "departure" : "departure is not") counted."
        return "The result counts each unique calendar day in \(target) within the displayed window. Moving between countries in the same region does not duplicate a day. Overflights are excluded. \(boundary)"
    }

    private func duplicateRule() {
        let copy = TrackingRule(name: "\(rule.name) copy", targetCode: rule.targetCode, category: rule.category,
                                goal: rule.goal, threshold: rule.threshold, period: rule.period,
                                windowDays: rule.windowDays, fixedStart: rule.fixedStart, fixedEnd: rule.fixedEnd,
                                countsArrival: rule.countsArrival, countsDeparture: rule.countsDeparture,
                                countsTransit: rule.countsTransit, includesUncertain: rule.includesUncertain,
                                warningThresholds: rule.warningThresholds, notes: rule.notes,
                                sortOrder: (try? modelContext.fetchCount(FetchDescriptor<TrackingRule>())) ?? 0)
        modelContext.insert(copy); try? modelContext.save()
    }
}

struct RuleEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppServices.self) private var services
    var rule: TrackingRule?
    @State private var name = ""
    @State private var targetCode = "SCHENGEN"
    @State private var category: RuleCategory = .visitor
    @State private var goal: RuleGoal = .maximum
    @State private var threshold = 90
    @State private var period: RulePeriod = .rolling
    @State private var windowDays = 180
    @State private var fixedStart = Date.now
    @State private var fixedEnd = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var countsArrival = true
    @State private var countsDeparture = true
    @State private var countsTransit = false
    @State private var includesUncertain = false
    @State private var warningDays = 14
    @State private var notes = ""
    @State private var showCountryPicker = false

    var body: some View {
        NavigationStack {
            Form {
                if rule == nil { templates }
                Section("Rule") {
                    TextField("Rule name", text: $name)
                    Button { showCountryPicker = true } label: {
                        LabeledContent("Country or region", value: "\(CountryCatalog.flag(for: targetCode)) \(CountryCatalog.name(for: targetCode))")
                    }.foregroundStyle(.primary)
                    Picker("Category", selection: $category) { ForEach(RuleCategory.allCases) { Text($0.rawValue).tag($0) } }
                    Picker("Goal", selection: $goal) { ForEach(RuleGoal.allCases) { Text($0.rawValue).tag($0) } }
                    Stepper("Threshold: \(threshold) days", value: $threshold, in: 1...3650)
                }
                Section("Calculation period") {
                    Picker("Period", selection: $period) { ForEach(RulePeriod.allCases) { Text($0.rawValue).tag($0) } }
                    if period == .rolling { Stepper("Window: \(windowDays) days", value: $windowDays, in: 1...3650) }
                    if period == .fixed {
                        DatePicker("Starts", selection: $fixedStart, displayedComponents: .date)
                        DatePicker("Ends", selection: $fixedEnd, in: fixedStart..., displayedComponents: .date)
                    }
                }
                Section("Counting") {
                    Toggle("Count arrival day", isOn: $countsArrival)
                    Toggle("Count departure day", isOn: $countsDeparture)
                    Toggle("Count airport transit", isOn: $countsTransit)
                    Toggle("Temporarily include uncertain days", isOn: $includesUncertain)
                    Stepper("Warn at \(warningDays) days remaining", value: $warningDays, in: 1...365)
                }
                Section("Notes") { TextField("Optional notes", text: $notes, axis: .vertical).lineLimit(2...5) }
                Section { Text("These are informational day counts, not legal advice. Verify the official rule that applies to you.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle(rule == nil ? "New Tracking Rule" : "Edit Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .sheet(isPresented: $showCountryPicker) { CountryPicker(selection: $targetCode, includesSchengen: true) }
            .onAppear { load() }
        }
    }

    private var templates: some View {
        Section("Common templates") {
            Button("Schengen 90 in 180") { applyTemplate("Schengen 90/180", "SCHENGEN", .visitor, .maximum, 90, .rolling, 180) }
            Button("183-day calendar year") { applyTemplate("183-day tax residency", targetCode, .calendarTax, .maximum, 183, .calendarYear, 365) }
            Button("183-day rolling year") { applyTemplate("Rolling 183-day tax residency", targetCode, .rollingTax, .maximum, 183, .rolling, 365) }
            Button("Minimum physical presence") { applyTemplate("Physical presence", targetCode, .minimumPresence, .minimum, 270, .rolling, 365) }
            Button("Maximum absence") { applyTemplate("Maximum absence", targetCode, .maximumAbsence, .maximum, 180, .rolling, 365) }
        }
    }

    private func applyTemplate(_ newName: String, _ code: String, _ newCategory: RuleCategory,
                               _ newGoal: RuleGoal, _ newThreshold: Int, _ newPeriod: RulePeriod, _ newWindow: Int) {
        name = newName; targetCode = code; category = newCategory; goal = newGoal
        threshold = newThreshold; period = newPeriod; windowDays = newWindow
    }

    private func load() {
        guard let rule else {
            if name.isEmpty { applyTemplate("Schengen 90/180", "SCHENGEN", .visitor, .maximum, 90, .rolling, 180) }
            warningDays = services.preferences.defaultWarningDays
            return
        }
        name = rule.name; targetCode = rule.targetCode; category = rule.category; goal = rule.goal
        threshold = rule.threshold; period = rule.period; windowDays = rule.windowDays
        fixedStart = rule.fixedStart ?? .now; fixedEnd = rule.fixedEnd ?? .now
        countsArrival = rule.countsArrival; countsDeparture = rule.countsDeparture
        countsTransit = rule.countsTransit; includesUncertain = rule.includesUncertain
        warningDays = rule.warningThresholds.filter { $0 > 0 }.max() ?? 14; notes = rule.notes
    }

    private func save() {
        let value = rule ?? TrackingRule(name: name, targetCode: targetCode, category: category, goal: goal,
                                         threshold: threshold, period: period)
        value.name = name.trimmingCharacters(in: .whitespacesAndNewlines); value.targetCode = targetCode
        value.category = category; value.goal = goal; value.threshold = threshold; value.period = period
        value.windowDays = windowDays; value.fixedStart = period == .fixed ? fixedStart : nil
        value.fixedEnd = period == .fixed ? fixedEnd : nil; value.countsArrival = countsArrival
        value.countsDeparture = countsDeparture; value.countsTransit = countsTransit
        value.includesUncertain = includesUncertain; value.warningThresholds = [warningDays, 14, 7, 3, 1, 0]
        value.notes = notes
        if rule == nil { modelContext.insert(value) }
        try? modelContext.save(); dismiss()
    }
}
