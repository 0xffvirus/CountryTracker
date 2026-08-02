import SwiftData
import SwiftUI

struct CountrySummaryView: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \Trip.arrival) private var allTrips: [Trip]
    let countryCode: String
    @State private var showEditor = false
    @State private var editingTrip: Trip?

    private var trips: [Trip] { allTrips.filter { $0.countryCode == countryCode && $0.type != .overflight } }
    private var allDays: Set<Date> { Set(trips.flatMap { DayCountingEngine.days(for: $0) }) }
    private var durations: [Int] { trips.map { DayCountingEngine.days(for: $0).count } }

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Text(CountryCatalog.flag(for: countryCode)).font(.system(size: 60)).accessibilityLabel(CountryCatalog.name(for: countryCode))
                    Text(CountryCatalog.name(for: countryCode)).font(.title.bold())
                    Text("\(allDays.count) total days").font(.title3).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(.vertical)
            }
            Section("Summary") {
                LabeledContent("Trips", value: "\(trips.count)")
                LabeledContent("First recorded visit", value: trips.first?.arrival.formattedDay() ?? "None")
                LabeledContent("Most recent visit", value: trips.last.map { ($0.departure ?? $0.arrival).formattedDay() } ?? "None")
                LabeledContent("Average trip", value: averageDuration)
                LabeledContent("Longest trip", value: "\(durations.max() ?? 0) days")
                LabeledContent("Current visit", value: trips.contains(where: \.isOngoing) ? "Currently here" : "Not current")
            }
            Section("Recorded days") {
                CountryDayGrid(dates: allDays)
            }
            Section("Visits") {
                if trips.isEmpty { Text("No visits recorded.").foregroundStyle(.secondary) }
                ForEach(trips.reversed()) { trip in NavigationLink { TripDetailView(trip: trip) } label: { TripRow(trip: trip) } }
            }
            Section {
                Button("Add a missing visit", systemImage: "plus") { showEditor = true }
                if let recent = trips.last {
                    Button("Correct most recent visit", systemImage: "pencil") { editingTrip = recent }
                }
            }
        }
        .navigationTitle("Country Summary").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) { TripEditorView() }
        .sheet(item: $editingTrip) { TripEditorView(trip: $0) }
    }

    private var averageDuration: String {
        guard !durations.isEmpty else { return "—" }
        let average = Double(durations.reduce(0, +)) / Double(durations.count)
        return String(format: "%.1f days", average)
    }
}

private struct CountryDayGrid: View {
    let dates: Set<Date>
    private var months: [Date] {
        let calendar = Calendar.current
        return Array(Set(dates.compactMap { calendar.date(from: calendar.dateComponents([.year, .month], from: $0)) })).sorted(by: >)
    }
    var body: some View {
        if months.isEmpty { Text("No calendar days are recorded.").foregroundStyle(.secondary) }
        ForEach(months.prefix(12), id: \.self) { month in
            VStack(alignment: .leading, spacing: 6) {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.subheadline.bold())
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 4) {
                    ForEach(1...daysIn(month), id: \.self) { number in
                        let date = Calendar.current.date(byAdding: .day, value: number - 1, to: month) ?? month
                        Text("\(number)").font(.caption2).frame(width: 28, height: 28)
                            .background(dates.contains(Calendar.current.startOfDay(for: date)) ? Color.blue : Color.secondary.opacity(0.08), in: Circle())
                            .foregroundStyle(dates.contains(Calendar.current.startOfDay(for: date)) ? .white : .secondary)
                            .accessibilityLabel("\(date.formattedDay()), \(dates.contains(Calendar.current.startOfDay(for: date)) ? "in country" : "not recorded in country")")
                    }
                }
            }.padding(.vertical, 4)
        }
    }
    private func daysIn(_ month: Date) -> Int { Calendar.current.range(of: .day, in: .month, for: month)?.count ?? 30 }
}
