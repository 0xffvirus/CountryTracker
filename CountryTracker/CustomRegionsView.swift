import SwiftData
import SwiftUI

struct CustomRegionsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var regions: [CustomRegion]
    @State private var showEditor = false
    @State private var editing: CustomRegion?
    var body: some View {
        List {
            if regions.isEmpty {
                EmptyActionView(icon: "globe.desk", title: "No custom regions", message: "Combine several countries into one shared day-count region.", actionTitle: "Create region") { showEditor = true }
            }
            ForEach(regions) { region in
                Button { editing = region } label: {
                    VStack(alignment: .leading) {
                        Text("🌍 \(region.name)").foregroundStyle(.primary)
                        Text(region.countryCodes.map { CountryCatalog.name(for: $0) }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }.onDelete { offsets in offsets.forEach { modelContext.delete(regions[$0]) }; try? modelContext.save() }
        }
        .navigationTitle("Custom Regions")
        .toolbar { Button("Add", systemImage: "plus") { showEditor = true } }
        .sheet(isPresented: $showEditor) { CustomRegionEditor() }
        .sheet(item: $editing) { CustomRegionEditor(region: $0) }
    }
}

private struct CustomRegionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    var region: CustomRegion?
    @State private var name = ""
    @State private var selected = Set<String>()
    @State private var search = ""
    private var countries: [CountryInfo] { search.isEmpty ? CountryCatalog.all : CountryCatalog.all.filter { $0.name.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        NavigationStack {
            List {
                Section { TextField("Region name", text: $name) }
                Section("Countries (\(selected.count))") {
                    ForEach(countries) { country in
                        Button {
                            if selected.contains(country.code) { selected.remove(country.code) } else { selected.insert(country.code) }
                        } label: {
                            HStack { Text(country.flag); Text(country.name).foregroundStyle(.primary); Spacer(); if selected.contains(country.code) { Image(systemName: "checkmark").foregroundStyle(.blue) } }
                        }
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle(region == nil ? "New Region" : "Edit Region")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(name.isEmpty || selected.isEmpty) }
            }
            .onAppear { name = region?.name ?? ""; selected = Set(region?.countryCodes ?? []) }
        }
    }
    private func save() {
        if let region { region.name = name; region.countryCodes = Array(selected).sorted() }
        else { modelContext.insert(CustomRegion(name: name, countryCodes: Array(selected).sorted())) }
        try? modelContext.save(); dismiss()
    }
}
