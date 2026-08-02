import SwiftData
import SwiftUI

enum HistoryMode: String, CaseIterable, Identifiable { case calendar = "Calendar", list = "List"; var id: String { rawValue } }

struct HistoryView: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \Trip.arrival, order: .reverse) private var trips: [Trip]
    @Binding var mode: HistoryMode

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("History display", selection: $mode) {
                    ForEach(HistoryMode.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).padding(.horizontal)
                if trips.isEmpty {
                    EmptyActionView(icon: "calendar.badge.plus", title: "No travel history",
                                    message: "Your calendar and trip list will appear here after you add or confirm a trip.",
                                    actionTitle: "Add a trip") { router.showAddTrip = true }
                    Spacer()
                } else if mode == .list {
                    HistoryListView(trips: trips)
                } else {
                    TravelCalendarView()
                }
            }
            .appBackground()
            .navigationTitle("History")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { router.showAddTrip = true } label: { Label("Add trip", systemImage: "plus") } } }
        }
    }
}

private struct HistoryListView: View {
    let trips: [Trip]
    private var years: [Int] { Array(Set(trips.map { Calendar.current.component(.year, from: $0.arrival) })).sorted(by: >) }
    var body: some View {
        List {
            ForEach(years, id: \.self) { year in
                Section(String(year)) {
                    ForEach(trips.filter { Calendar.current.component(.year, from: $0.arrival) == year }) { trip in
                        NavigationLink { TripDetailView(trip: trip) } label: { TripRow(trip: trip) }
                    }
                }
            }
        }.scrollContentBackground(.hidden)
    }
}

struct TripRow: View {
    @Environment(AppServices.self) private var services
    let trip: Trip
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(CountryCatalog.flag(for: trip.countryCode)).font(.title2)
                .accessibilityLabel(CountryCatalog.name(for: trip.countryCode))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(CountryCatalog.name(for: trip.countryCode)).font(.headline)
                    if trip.confidence.isUncertain || trip.type == .unknown {
                        Image(systemName: "questionmark.diamond.fill").foregroundStyle(.orange).accessibilityLabel("Needs review")
                    }
                    if trip.type == .airportTransit { Text("Transit").font(.caption.bold()).foregroundStyle(.orange) }
                    if trip.type == .overflight { Text("Overflight").font(.caption.bold()).foregroundStyle(.secondary) }
                }
                Text(dateRange).font(.subheadline).foregroundStyle(.secondary)
                Text(durationText).font(.caption.weight(.medium))
            }
        }.padding(.vertical, 4)
    }

    private var dateRange: String {
        if trip.isOngoing { return "\(services.preferences.formattedDate(trip.arrival)) – Present" }
        let departure = trip.departure ?? trip.arrival
        if Calendar.current.isDate(trip.arrival, inSameDayAs: departure) {
            let hours = max(0, Calendar.current.dateComponents([.hour], from: trip.arrival, to: departure).hour ?? 0)
            return hours > 0 ? "\(services.preferences.formattedDate(trip.arrival)) · \(hours) hours" : services.preferences.formattedDate(trip.arrival)
        }
        return "\(services.preferences.formattedDate(trip.arrival)) – \(services.preferences.formattedDate(departure))"
    }
    private var durationText: String {
        let count = DayCountingEngine.days(for: trip).count
        return "\(count) \(count == 1 ? "calendar day" : "calendar days")"
    }
}

struct TripCompactRow: View {
    @Environment(AppServices.self) private var services
    let trip: Trip
    var body: some View {
        HStack {
            Text(CountryCatalog.flag(for: trip.countryCode))
            VStack(alignment: .leading) {
                Text(CountryCatalog.name(for: trip.countryCode))
                Text("\(services.preferences.formattedDate(trip.arrival)) – \(trip.isOngoing ? "Present" : services.preferences.formattedDate(trip.departure ?? trip.arrival))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct TravelCalendarView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Trip.arrival) private var trips: [Trip]
    @State private var month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: .now)) ?? .now

    private var calendar: Calendar { DayCountingEngine.calendar(services.preferences.firstWeekday) }
    private var days: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month),
              let first = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) else { return [] }
        let weekday = calendar.component(.weekday, from: first)
        let prefix = (weekday - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: prefix) + range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: first) }
    }
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let index = calendar.firstWeekday - 1
        return Array(symbols[index...] + symbols[..<index])
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Button { changeMonth(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous month")
                    Spacer(); Text(month.formatted(.dateTime.month(.wide).year())).font(.title3.bold())
                    Spacer(); Button { changeMonth(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next month")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 7) {
                    ForEach(weekdaySymbols, id: \.self) { Text($0).font(.caption.bold()).foregroundStyle(.secondary) }
                    ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                        if let day { CalendarDayCell(day: day, trips: tripsFor(day), showFlags: services.preferences.showCalendarFlags) }
                        else { Color.clear.frame(height: 58) }
                    }
                }
                if tripsForMonth.isEmpty {
                    EmptyActionView(icon: "calendar", title: "No trips this month", message: "Move to another month or add missing travel history.", actionTitle: nil)
                }
            }.padding()
        }
    }

    private var tripsForMonth: [Trip] { days.compactMap { $0 }.flatMap(tripsFor).uniqued(by: \.id) }
    private func tripsFor(_ day: Date) -> [Trip] { trips.filter { DayCountingEngine.days(for: $0).contains(calendar.startOfDay(for: day)) } }
    private func changeMonth(_ value: Int) { month = calendar.date(byAdding: .month, value: value, to: month) ?? month }
}

private struct CalendarDayCell: View {
    let day: Date
    let trips: [Trip]
    let showFlags: Bool
    var body: some View {
        NavigationLink { DayDetailView(date: day) } label: {
            VStack(spacing: 3) {
                Text("\(Calendar.current.component(.day, from: day))").font(.subheadline.weight(Calendar.current.isDateInToday(day) ? .bold : .regular))
                Text(showFlags ? trips.prefix(3).map { CountryCatalog.flag(for: $0.countryCode) }.joined() : (trips.isEmpty ? "" : "•"))
                    .font(.caption).lineLimit(1).minimumScaleFactor(0.6)
                if trips.contains(where: { $0.confidence.isUncertain || $0.type == .unknown }) {
                    Image(systemName: "questionmark.circle.fill").font(.caption2).foregroundStyle(.orange)
                } else { Color.clear.frame(height: 10) }
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Calendar.current.isDateInToday(day) ? Color.blue.opacity(0.16) : trips.isEmpty ? Color.secondary.opacity(0.05) : Color.blue.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("\(day.formattedDay()), \(trips.isEmpty ? "no location recorded" : trips.map { CountryCatalog.name(for: $0.countryCode) }.joined(separator: ", "))")
    }
}

private extension Array {
    func uniqued<Key: Hashable>(by keyPath: KeyPath<Element, Key>) -> [Element] {
        var keys = Set<Key>(); return filter { keys.insert($0[keyPath: keyPath]).inserted }
    }
}
