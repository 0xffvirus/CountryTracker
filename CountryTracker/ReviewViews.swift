import SwiftData
import SwiftUI

struct UncertainDaysView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @State private var selectedTrip: Trip?

    private var uncertainTrips: [Trip] { trips.filter { $0.confidence.isUncertain || $0.type == .unknown } }
    var body: some View {
        NavigationStack {
            List {
                if uncertainTrips.isEmpty {
                    EmptyActionView(icon: "checkmark.seal.fill", title: "Travel history fully reviewed",
                                    message: "There are no uncertain location days waiting for you.", actionTitle: nil)
                } else {
                    Section { Text("Review limited, conflicting, photo-only, or partial evidence. Manual corrections are preserved and take precedence over later automatic evidence.").font(.footnote).foregroundStyle(.secondary) }
                    ForEach(uncertainTrips) { trip in
                        Section {
                            Button { selectedTrip = trip } label: { TripRow(trip: trip).foregroundStyle(.primary) }
                            HStack {
                                Button("Confirm") { confirm(trip) }.buttonStyle(.bordered)
                                Button("Transit") { setType(.airportTransit, trip) }.buttonStyle(.bordered)
                                Button("Exclude") { setType(.overflight, trip) }.buttonStyle(.bordered)
                            }.font(.caption)
                        }
                    }
                }
            }
            .navigationTitle("Review Uncertain Days")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $selectedTrip) { TripEditorView(trip: $0) }
        }
    }
    private func confirm(_ trip: Trip) { trip.confidence = .confirmed; if trip.type == .unknown { trip.type = .normal }; trip.source = .corrected; trip.lastModified = .now; try? modelContext.save() }
    private func setType(_ type: TripType, _ trip: Trip) { trip.type = type; trip.confidence = .confirmed; trip.source = .corrected; trip.lastModified = .now; try? modelContext.save() }
}

struct PhotoSuggestionsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PhotoTripSuggestion.arrival) private var suggestions: [PhotoTripSuggestion]
    @Query private var trips: [Trip]
    @State private var editing: PhotoTripSuggestion?
    @State private var error: String?
    var body: some View {
        List {
            if suggestions.isEmpty {
                EmptyActionView(icon: "photo.badge.checkmark", title: "No photo trip suggestions",
                                message: "No pending suggestions were found. Scanning never saves a trip without your confirmation.", actionTitle: nil)
            }
            ForEach(suggestions) { suggestion in
                VStack(alignment: .leading, spacing: 9) {
                    Text("\(CountryCatalog.flag(for: suggestion.countryCode)) \(CountryCatalog.name(for: suggestion.countryCode))").font(.headline)
                    Text("\(suggestion.arrival.formattedDay()) – \(suggestion.departure.formattedDay())")
                    Text("\(suggestion.confidence.rawValue) · \(suggestion.evidenceCount) located photos").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("Accept") { accept(suggestion) }.buttonStyle(.borderedProminent)
                        Button("Edit") { editing = suggestion }.buttonStyle(.bordered)
                        Button("Reject", role: .destructive) { modelContext.delete(suggestion); try? modelContext.save() }.buttonStyle(.bordered)
                    }
                }.padding(.vertical, 6)
            }
            if let error { Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) } }
        }
        .navigationTitle("Photo Suggestions")
        .sheet(item: $editing) { PhotoSuggestionEditor(suggestion: $0) }
    }
    private func accept(_ suggestion: PhotoTripSuggestion) {
        let candidate = Trip(countryCode: suggestion.countryCode, arrival: suggestion.arrival, departure: suggestion.departure,
                             source: .photo, confidence: suggestion.confidence)
        guard DayCountingEngine.overlaps(candidate, trips: trips).isEmpty else {
            error = "This suggestion overlaps existing history. Edit its dates or reject it; no duplicate was created."; return
        }
        modelContext.insert(candidate); modelContext.delete(suggestion); try? modelContext.save(); error = nil
    }
}

private struct PhotoSuggestionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let suggestion: PhotoTripSuggestion
    @State private var country = ""
    @State private var arrival = Date.now
    @State private var departure = Date.now
    @State private var showPicker = false
    var body: some View {
        NavigationStack {
            Form {
                Button { showPicker = true } label: { LabeledContent("Country", value: CountryCatalog.name(for: country)) }.foregroundStyle(.primary)
                DatePicker("Arrival", selection: $arrival)
                DatePicker("Departure", selection: $departure, in: arrival...)
                Text("Editing this suggestion does not add it to travel history. Return to the suggestions list and choose Accept when ready.").font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Edit Suggestion")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { suggestion.countryCode = country; suggestion.arrival = arrival; suggestion.departure = departure; try? modelContext.save(); dismiss() } }
            }
            .sheet(isPresented: $showPicker) { CountryPicker(selection: $country) }
            .onAppear { country = suggestion.countryCode; arrival = suggestion.arrival; departure = suggestion.departure }
        }
    }
}
