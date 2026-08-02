import SwiftUI

struct CountryPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String
    var includesSchengen = false
    @State private var search = ""

    private var countries: [CountryInfo] {
        let base = CountryCatalog.all
        let values = includesSchengen ? [CountryInfo(code: "SCHENGEN", name: "Schengen Area")] + base : base
        return search.isEmpty ? values : values.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.code.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List(countries) { country in
                Button {
                    selection = country.code; dismiss()
                } label: {
                    HStack {
                        Text(country.flag).font(.title2)
                        Text(country.name).foregroundStyle(.primary)
                        Spacer()
                        if selection == country.code { Image(systemName: "checkmark").foregroundStyle(.blue) }
                    }
                }
                .accessibilityLabel("\(country.name)\(selection == country.code ? ", selected" : "")")
                .accessibilityIdentifier("country.\(country.code)")
            }
            .searchable(text: $search, prompt: "Search countries")
            .navigationTitle("Choose Country")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
