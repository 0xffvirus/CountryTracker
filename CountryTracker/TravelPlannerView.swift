import SwiftData
import SwiftUI

struct TravelPlannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @Query(sort: \TrackingRule.sortOrder) private var rules: [TrackingRule]
    @Query private var regions: [CustomRegion]
    @State private var selectedRuleID: UUID?
    @State private var countryCode = "SCHENGEN"
    @State private var arrival = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var departure = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @State private var result: PlanningResult?
    @State private var showCountryPicker = false
    @State private var error: String?
    @State private var confirmSave = false

    private var selectedRule: TrackingRule? { rules.first { $0.id == selectedRuleID } }

    var body: some View {
        NavigationStack {
            Form {
                if rules.isEmpty {
                    EmptyActionView(icon: "gauge.with.dots.needle.0percent", title: "A rule is needed",
                                    message: "Create an active rule before simulating a future trip.", actionTitle: nil)
                } else {
                    Section("Simulation") {
                        Picker("Tracking rule", selection: $selectedRuleID) {
                            Text("Choose a rule").tag(nil as UUID?)
                            ForEach(rules.filter { !$0.isPaused }) { Text($0.name).tag($0.id as UUID?) }
                        }
                        Button { showCountryPicker = true } label: {
                            LabeledContent("Destination", value: "\(CountryCatalog.flag(for: countryCode)) \(CountryCatalog.name(for: countryCode))")
                        }.foregroundStyle(.primary)
                        DatePicker("Arrival", selection: $arrival)
                        DatePicker("Departure", selection: $departure)
                        Button("Calculate impact", systemImage: "function") { calculate() }.buttonStyle(.borderedProminent)
                    }
                    if let result { resultSection(result) }
                    if let error { Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) } }
                }
            }
            .navigationTitle("Plan a Future Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showCountryPicker) { CountryPicker(selection: $countryCode, includesSchengen: true) }
            .confirmationDialog("Save simulated trip to real history?", isPresented: $confirmSave, titleVisibility: .visible) {
                Button("Save as real trip") { saveTrip() }
            } message: { Text("This is the only action that converts the simulation into travel history. All calculations and widgets will update.") }
            .onAppear { if selectedRuleID == nil { selectedRuleID = rules.first(where: { !$0.isPaused })?.id; countryCode = selectedRule?.targetCode ?? countryCode } }
        }
    }

    @ViewBuilder private func resultSection(_ value: PlanningResult) -> some View {
        Section("Projected result") {
            Label(value.exceeds ? "Trip exceeds the allowance by \(value.overBy) days" : value.simulated.usedDays == value.simulated.threshold ? "Trip exactly reaches the threshold" : "Trip remains within the selected threshold",
                  systemImage: value.exceeds ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(value.exceeds ? .red : .green).font(.headline)
            LabeledContent("Trip consumes", value: "\(value.tripDays) calendar days")
            LabeledContent("Before trip", value: "\(value.base.usedDays) of \(value.base.threshold)")
            LabeledContent("After trip", value: "\(value.simulated.usedDays) of \(value.simulated.threshold)")
            LabeledContent("Estimated remaining", value: "\(value.simulated.remaining) days")
            if let limitDate = value.limitDate { LabeledContent("Threshold reached on", value: limitDate.formattedDay()) }
            if let safer = value.earliestSaferArrival { LabeledContent("Earliest safer arrival", value: safer.formattedDay()) }
            if value.base.usedDays + value.tripDays > value.simulated.usedDays {
                Text("Some older qualifying days leave the rolling window during the planned stay.").font(.footnote).foregroundStyle(.secondary)
            }
            Text("This is a simulation. It has not changed real history.").font(.footnote.bold()).foregroundStyle(.blue)
            Button("Save simulation as a real trip", systemImage: "square.and.arrow.down") { confirmSave = true }
        }
    }

    private func calculate() {
        error = nil; result = nil
        guard departure >= arrival else { error = "Departure cannot be earlier than arrival."; return }
        guard let rule = selectedRule else { error = "Choose a tracking rule."; return }
        let candidate = Trip(countryCode: countryCode, arrival: arrival, departure: departure)
        if !DayCountingEngine.overlaps(candidate, trips: trips).isEmpty {
            error = "The proposed trip overlaps real or planned travel history. Adjust the dates before calculating."
            return
        }
        if arrival < Calendar.current.startOfDay(for: .now) {
            error = "The proposed arrival is in the past. You can still calculate it, but use Add Trip to record past travel."
        }
        result = TravelPlanner.simulate(countryCode: countryCode, arrival: arrival, departure: departure,
                                        rule: rule, trips: trips, regions: regions)
    }

    private func saveTrip() {
        let candidate = Trip(countryCode: countryCode, arrival: arrival, departure: departure, source: .manual, confidence: .confirmed)
        guard DayCountingEngine.overlaps(candidate, trips: trips).isEmpty else { error = "The trip now conflicts with saved history and was not added."; return }
        modelContext.insert(candidate); try? modelContext.save(); dismiss()
    }
}
