import SwiftData
import SwiftUI

private struct TripDraft {
    var countryCode: String
    var arrival: Date
    var departure: Date
    var isOngoing: Bool
    var type: TripType
    var confidence: ConfidenceLevel
    var notes: String
    var excludedRuleIDs: [String]
}

struct TripEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.arrival) private var allTrips: [Trip]
    @Query(sort: \TrackingRule.sortOrder) private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    var trip: Trip?
    @State private var countryCode = ""
    @State private var arrival = Date.now
    @State private var departure = Date.now
    @State private var isOngoing = false
    @State private var type: TripType = .normal
    @State private var confidence: ConfidenceLevel = .confirmed
    @State private var notes = ""
    @State private var excludedRuleIDs = Set<String>()
    @State private var showCountryPicker = false
    @State private var errorMessage: String?
    @State private var conflicts: [Trip] = []
    @State private var showConflictResolution = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Destination") {
                    Button { showCountryPicker = true } label: {
                        LabeledContent("Country", value: countryCode.isEmpty ? "Choose" : "\(CountryCatalog.flag(for: countryCode)) \(CountryCatalog.name(for: countryCode))")
                    }.foregroundStyle(.primary)
                        .accessibilityIdentifier("tripCountryButton")
                    Picker("Trip type", selection: $type) { ForEach(TripType.allCases) { Text($0.rawValue).tag($0) } }
                    Picker("Location confidence", selection: $confidence) {
                        ForEach(ConfidenceLevel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
                Section("Dates and times") {
                    DatePicker("Arrival", selection: $arrival)
                    Toggle("Still in this country", isOn: $isOngoing)
                    if !isOngoing { DatePicker("Departure", selection: $departure) }
                    Text("Arrival and departure are counted as calendar days unless a tracking rule says otherwise.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Rule inclusion") {
                    if rules.isEmpty { Text("No rules configured. This trip will remain available when you add one later.").foregroundStyle(.secondary) }
                    ForEach(rules) { rule in
                        Toggle("Exclude from \(rule.name)", isOn: exclusionBinding(rule))
                    }
                }
                Section("Personal note") { TextField("Optional note", text: $notes, axis: .vertical).lineLimit(2...6) }
                if let errorMessage {
                    Section { Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                }
            }
            .navigationTitle(trip == nil ? "Add Trip" : "Edit Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Review & Save") { reviewSave() }.accessibilityIdentifier("saveTripButton") }
            }
            .sheet(isPresented: $showCountryPicker) { CountryPicker(selection: $countryCode) }
            .sheet(isPresented: $showConflictResolution) { conflictSheet }
            .onAppear { load() }
        }
    }

    private func exclusionBinding(_ rule: TrackingRule) -> Binding<Bool> {
        Binding(get: { excludedRuleIDs.contains(rule.id.uuidString) }, set: { value in
            if value { excludedRuleIDs.insert(rule.id.uuidString) } else { excludedRuleIDs.remove(rule.id.uuidString) }
        })
    }

    private var draft: TripDraft {
        TripDraft(countryCode: countryCode, arrival: arrival, departure: departure, isOngoing: isOngoing,
                  type: type, confidence: confidence, notes: notes, excludedRuleIDs: Array(excludedRuleIDs))
    }

    private var conflictSheet: some View {
        NavigationStack {
            List {
                Section {
                    Label("This date range overlaps existing history. Choose how to resolve it; CountryTracker will not silently assign two full-day countries.",
                          systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Section("Conflicting trips") { ForEach(conflicts) { TripCompactRow(trip: $0) } }
                Section("Calculation changes") {
                    ForEach(ruleChanges, id: \.self) { Text($0).font(.subheadline) }
                    if ruleChanges.isEmpty { Text("No active rule total changes in its current window.").foregroundStyle(.secondary) }
                }
                Section {
                    Button("Replace overlapping portions", systemImage: "arrow.triangle.2.circlepath") {
                        replaceOverlapsAndSave(); showConflictResolution = false
                    }
                    Text("Keeps non-overlapping portions of existing trips and removes portions covered by this correction.").font(.caption).foregroundStyle(.secondary)
                    Button("Save as uncertain multi-country travel", systemImage: "questionmark.diamond") {
                        save(markForReview: true); showConflictResolution = false
                    }
                    Text("Preserves both records and marks this trip for review. Use this for genuine travel through multiple countries in one day.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Resolve Date Conflict")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Edit dates") { showConflictResolution = false } } }
        }
    }

    private var ruleChanges: [String] {
        let candidate = makeCandidate()
        return rules.compactMap { rule in
            let old = DayCountingEngine.result(for: rule, trips: allTrips, regions: regions)
            let comparisonTrips = allTrips.filter { $0.id != trip?.id } + [candidate]
            let new = DayCountingEngine.result(for: rule, trips: comparisonTrips, regions: regions)
            guard old.usedDays != new.usedDays else { return nil }
            return "\(rule.name): \(old.usedDays) → \(new.usedDays) days"
        }
    }

    private func load() {
        guard let trip else {
            if ProcessInfo.processInfo.arguments.contains("-ui-testing-prefill-trip") { countryCode = "SE" }
            return
        }
        countryCode = trip.countryCode; arrival = trip.arrival; departure = trip.departure ?? .now
        isOngoing = trip.isOngoing; type = trip.type; confidence = trip.confidence
        notes = trip.notes; excludedRuleIDs = Set(trip.excludedRuleIDs)
    }

    private func reviewSave() {
        errorMessage = nil
        guard !countryCode.isEmpty else { errorMessage = "Choose a country before saving."; return }
        guard isOngoing || departure >= arrival else { errorMessage = "Departure cannot be earlier than arrival."; return }
        let candidate = makeCandidate()
        conflicts = DayCountingEngine.overlaps(candidate, trips: allTrips, ignoringID: trip?.id)
        if conflicts.isEmpty { save(markForReview: false) }
        else { showConflictResolution = true }
    }

    private func makeCandidate() -> Trip {
        Trip(id: trip?.id ?? UUID(), countryCode: draft.countryCode, arrival: draft.arrival,
             departure: draft.isOngoing ? nil : draft.departure, isOngoing: draft.isOngoing,
             type: draft.type, source: trip == nil ? .manual : .corrected, confidence: draft.confidence,
             notes: draft.notes, excludedRuleIDs: draft.excludedRuleIDs)
    }

    private func save(markForReview: Bool) {
        let value = trip ?? Trip(countryCode: countryCode, arrival: arrival)
        value.countryCode = countryCode; value.arrival = arrival
        value.departure = isOngoing ? nil : departure; value.isOngoing = isOngoing
        value.type = type; value.source = trip == nil ? .manual : .corrected
        value.confidence = markForReview ? .review : confidence; value.notes = notes
        value.excludedRuleIDs = Array(excludedRuleIDs); value.lastModified = .now
        if trip == nil { modelContext.insert(value) }
        try? modelContext.save(); dismiss()
    }

    private func replaceOverlapsAndSave() {
        let candidateEnd = isOngoing ? Date.distantFuture : departure
        for existing in conflicts {
            let existingEnd = existing.isOngoing ? Date.distantFuture : (existing.departure ?? existing.arrival)
            if arrival <= existing.arrival && candidateEnd >= existingEnd {
                modelContext.delete(existing)
            } else if existing.arrival < arrival && existingEnd > candidateEnd && !isOngoing {
                let oldEnd = existing.departure
                let oldOngoing = existing.isOngoing
                existing.departure = arrival.addingTimeInterval(-1); existing.isOngoing = false; existing.source = .corrected
                let after = Trip(countryCode: existing.countryCode, arrival: candidateEnd.addingTimeInterval(1),
                                 departure: oldOngoing ? nil : oldEnd, isOngoing: oldOngoing, type: existing.type,
                                 source: .corrected, confidence: existing.confidence, notes: existing.notes,
                                 excludedRuleIDs: existing.excludedRuleIDs)
                modelContext.insert(after)
            } else if existing.arrival < arrival {
                existing.departure = arrival.addingTimeInterval(-1); existing.isOngoing = false; existing.source = .corrected
            } else if !isOngoing {
                existing.arrival = candidateEnd.addingTimeInterval(1); existing.source = .corrected
            }
            existing.lastModified = .now
        }
        save(markForReview: false)
    }
}

struct TripDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppServices.self) private var services
    @Query(sort: \Trip.arrival) private var allTrips: [Trip]
    @Query private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    let trip: Trip
    @State private var showEditor = false
    @State private var confirmDelete = false
    @State private var showSplit = false
    @State private var splitDate = Date.now
    @State private var message: String?

    private var affectedRules: [TrackingRule] {
        rules.filter { rule in
            CountryCatalog.contains(countryCode: trip.countryCode, targetCode: rule.targetCode, customRegions: regions)
                || rule.category == .maximumAbsence
        }
    }
    private var adjacent: Trip? {
        allTrips.filter { $0.id != trip.id && $0.countryCode == trip.countryCode }.min { lhs, rhs in
            abs(lhs.arrival.timeIntervalSince(trip.departure ?? trip.arrival)) < abs(rhs.arrival.timeIntervalSince(trip.departure ?? trip.arrival))
        }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Text(CountryCatalog.flag(for: trip.countryCode)).font(.system(size: 48))
                    VStack(alignment: .leading) {
                        Text(CountryCatalog.name(for: trip.countryCode)).font(.title2.bold())
                        Text(trip.type.rawValue).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 5)
            }
            Section("Timing") {
                LabeledContent("Entry", value: services.preferences.formattedDateTime(trip.arrival))
                LabeledContent("Exit", value: trip.isOngoing ? "Ongoing" : services.preferences.formattedDateTime(trip.departure ?? trip.arrival))
                LabeledContent("Calendar days", value: "\(DayCountingEngine.days(for: trip).count)")
                LabeledContent("Elapsed duration", value: elapsedDuration)
            }
            Section("Evidence") {
                LabeledContent("Created from", value: trip.source.rawValue)
                LabeledContent("Confidence", value: trip.confidence.rawValue)
                if trip.confidence.isUncertain { Label("Review recommended", systemImage: "questionmark.diamond.fill").foregroundStyle(.orange) }
            }
            Section("Rules affected") {
                if affectedRules.isEmpty { Text("No current rules match this country.").foregroundStyle(.secondary) }
                ForEach(affectedRules) { rule in
                    let result = DayCountingEngine.result(for: rule, trips: allTrips, regions: regions)
                    LabeledContent(rule.name, value: trip.excludedRuleIDs.contains(rule.id.uuidString) ? "Excluded" : "\(result.usedDays) total days")
                }
            }
            Section("Notes") { Text(trip.notes.isEmpty ? "No personal note." : trip.notes).foregroundStyle(trip.notes.isEmpty ? .secondary : .primary) }
            if let message { Section { Text(message).foregroundStyle(.orange) } }
            Section("Actions") {
                Button("Edit trip", systemImage: "pencil") { showEditor = true }
                Button("Split trip", systemImage: "scissors") { prepareSplit() }
                    .disabled(DayCountingEngine.days(for: trip).count < 2)
                Button("Merge compatible adjacent trip", systemImage: "arrow.triangle.merge") { merge() }
                    .disabled(!canMerge)
                Button("Delete trip", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle("Trip Details").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) { TripEditorView(trip: trip) }
        .sheet(isPresented: $showSplit) { splitSheet }
        .alert("Delete this trip?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete trip", role: .destructive) { modelContext.delete(trip); try? modelContext.save(); dismiss() }
        } message: { Text("All Home, calendar, rule, planning, statistics, and widget totals will update.") }
    }

    private var elapsedDuration: String {
        let end = trip.isOngoing ? Date.now : (trip.departure ?? trip.arrival)
        return Duration.seconds(max(0, end.timeIntervalSince(trip.arrival))).formatted(.units(allowed: [.days, .hours], width: .wide))
    }
    private var canMerge: Bool {
        guard let adjacent else { return false }
        let leftEnd = trip.departure ?? trip.arrival
        let rightEnd = adjacent.departure ?? adjacent.arrival
        return max(trip.arrival, adjacent.arrival).timeIntervalSince(min(leftEnd, rightEnd)) <= 86_400
            || abs(adjacent.arrival.timeIntervalSince(leftEnd)) <= 86_400
            || abs(trip.arrival.timeIntervalSince(rightEnd)) <= 86_400
    }
    private var splitSheet: some View {
        NavigationStack {
            Form {
                DatePicker("Start second trip", selection: $splitDate,
                           in: trip.arrival...(trip.departure ?? Date.now), displayedComponents: [.date, .hourAndMinute])
                Text("The first portion ends immediately before this time. Both parts retain the country, type, notes, and rule exclusions.").font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Split Trip")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showSplit = false } }
                ToolbarItem(placement: .confirmationAction) { Button("Split") { split() }.disabled(splitDate <= trip.arrival) }
            }
        }.presentationDetents([.medium])
    }
    private func prepareSplit() {
        splitDate = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: trip.arrival)) ?? trip.arrival
        showSplit = true
    }
    private func split() {
        let oldEnd = trip.departure; let oldOngoing = trip.isOngoing
        trip.departure = splitDate.addingTimeInterval(-1); trip.isOngoing = false; trip.source = .corrected; trip.lastModified = .now
        let second = Trip(countryCode: trip.countryCode, arrival: splitDate, departure: oldOngoing ? nil : oldEnd,
                          isOngoing: oldOngoing, type: trip.type, source: .corrected,
                          confidence: trip.confidence, notes: trip.notes, excludedRuleIDs: trip.excludedRuleIDs)
        modelContext.insert(second); try? modelContext.save(); showSplit = false
    }
    private func merge() {
        guard let adjacent, canMerge else { message = "No compatible adjacent trip is available."; return }
        let starts = [trip.arrival, adjacent.arrival]
        let ongoing = trip.isOngoing || adjacent.isOngoing
        let ends = [trip.departure ?? trip.arrival, adjacent.departure ?? adjacent.arrival]
        trip.arrival = starts.min() ?? trip.arrival; trip.departure = ongoing ? nil : ends.max()
        trip.isOngoing = ongoing; trip.source = .corrected; trip.lastModified = .now
        if !adjacent.notes.isEmpty && !trip.notes.contains(adjacent.notes) { trip.notes += trip.notes.isEmpty ? adjacent.notes : "\n\(adjacent.notes)" }
        trip.excludedRuleIDs = Array(Set(trip.excludedRuleIDs + adjacent.excludedRuleIDs))
        modelContext.delete(adjacent); try? modelContext.save(); message = "Adjacent trips merged."
    }
}

struct DayDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.arrival) private var allTrips: [Trip]
    @Query private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    let date: Date
    @State private var correctedCountry = ""
    @State private var showPicker = false

    private var day: Date { DayCountingEngine.calendar().startOfDay(for: date) }
    private var trips: [Trip] { allTrips.filter { DayCountingEngine.days(for: $0).contains(day) } }

    var body: some View {
        List {
            Section("Timeline") {
                if trips.isEmpty { Text("No location evidence is recorded for this day.").foregroundStyle(.secondary) }
                ForEach(trips.sorted(by: { $0.arrival < $1.arrival })) { trip in
                    NavigationLink { TripDetailView(trip: trip) } label: {
                        VStack(alignment: .leading) {
                            Text("\(CountryCatalog.flag(for: trip.countryCode)) \(CountryCatalog.name(for: trip.countryCode))").font(.headline)
                            Text("\(trip.arrival.formatted(date: .omitted, time: .shortened)) – \(trip.isOngoing ? "ongoing" : (trip.departure ?? trip.arrival).formatted(date: .omitted, time: .shortened)) · \(trip.type.rawValue)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Evidence and confidence") {
                ForEach(trips) { trip in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(trip.source.rawValue).font(.subheadline.weight(.semibold))
                        Text("\(trip.confidence.rawValue). \(evidenceExplanation(trip))").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Rule effects") {
                ForEach(rules) { rule in
                    let result = DayCountingEngine.result(for: rule, trips: allTrips, regions: regions, calculationDate: max(date, .now))
                    let counted = result.countedDays.contains { Calendar.current.isDate($0.date, inSameDayAs: date) }
                    LabeledContent(rule.name, value: counted ? "Counted" : "Not counted")
                }
            }
            Section("Correct this day") {
                Button("Assign country", systemImage: "globe") { correctedCountry = trips.first?.countryCode ?? ""; showPicker = true }
                Button("Mark as airport transit", systemImage: "airplane") { updateType(.airportTransit) }
                Button("Exclude as overflight", systemImage: "airplane.circle") { updateType(.overflight) }
                if trips.count > 1 { Label("Multiple countries are recorded. Confirm the timeline or edit the trips.", systemImage: "questionmark.diamond.fill").foregroundStyle(.orange) }
            }
        }
        .navigationTitle(date.formatted(date: .complete, time: .omitted)).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPicker) { CountryPicker(selection: $correctedCountry).onDisappear { applyCountryCorrection() } }
    }

    private func evidenceExplanation(_ trip: Trip) -> String {
        switch trip.source {
        case .automatic: return "Location evidence identified this country."
        case .photo: return "Dated photo location evidence suggested this stay."
        case .manual: return "You entered this trip manually."
        case .corrected: return "A manual correction takes precedence over automatic evidence."
        }
    }
    private func applyCountryCorrection() {
        guard !correctedCountry.isEmpty else { return }
        if let trip = trips.first {
            trip.countryCode = correctedCountry; trip.source = .corrected; trip.confidence = .confirmed; trip.lastModified = .now
        } else {
            modelContext.insert(Trip(countryCode: correctedCountry, arrival: day,
                                     departure: Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: day),
                                     source: .corrected, confidence: .confirmed))
        }
        try? modelContext.save()
    }
    private func updateType(_ type: TripType) {
        guard let trip = trips.first else { return }
        trip.type = type; trip.source = .corrected; trip.confidence = .confirmed; trip.lastModified = .now; try? modelContext.save()
    }
}
