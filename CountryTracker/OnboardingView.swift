import Photos
import SwiftData
import SwiftUI

struct OnboardingView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.modelContext) private var modelContext
    @Query private var trips: [Trip]
    @Query private var existingRules: [TrackingRule]
    @State private var step = 0
    @State private var residenceCountry = ""
    @State private var citizenshipCountry = ""
    @State private var showResidencePicker = false
    @State private var showCitizenshipPicker = false
    @State private var addSchengen = true
    @State private var addResidency = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule().fill(index <= step ? Color.blue : Color.secondary.opacity(0.2)).frame(height: 5)
                }
            }.padding()
            TabView(selection: $step) {
                welcome.tag(0)
                privacy.tag(1)
                location.tag(2)
                photos.tag(3)
                setup.tag(4)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.easeInOut, value: step)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .interactiveDismissDisabled()
        .sheet(isPresented: $showResidencePicker) { CountryPicker(selection: $residenceCountry) }
        .sheet(isPresented: $showCitizenshipPicker) { CountryPicker(selection: $citizenshipCountry) }
    }

    private var welcome: some View {
        OnboardingPage(icon: "globe.americas.fill", title: "Know your days, wherever you go",
                       message: "CountryTracker builds your private travel timeline and keeps visa, tax-residency, and physical-presence day counts in view.") {
            Button("Continue") { step = 1 }.buttonStyle(OnboardingPrimaryButton())
        }
    }

    private var privacy: some View {
        OnboardingPage(icon: "lock.shield.fill", title: "Your travel history stays yours",
                       message: "No account is required. Your travel history is stored on this device and is not sent to an external travel-history service. You can review, correct, export, or delete it at any time.") {
            VStack(spacing: 12) {
                Label("No login or sign-up", systemImage: "person.crop.circle.badge.xmark")
                Label("You control every saved trip", systemImage: "hand.raised.fill")
                Button("Continue") { step = 2 }.buttonStyle(OnboardingPrimaryButton())
            }
        }
    }

    private var location: some View {
        OnboardingPage(icon: "location.fill", title: "Automatic country detection",
                       message: "With your permission, the app uses occasional location evidence to determine which country you spend each day in. It does not treat overflights as visits, and uncertain results remain reviewable.") {
            VStack(spacing: 12) {
                Button("Allow Location Access") {
                    services.location.requestPermission(); step = 3
                }.buttonStyle(OnboardingPrimaryButton())
                Button("Continue with manual tracking") {
                    services.preferences.automaticTracking = false; step = 3
                }.buttonStyle(.bordered)
            }
        }
    }

    private var photos: some View {
        OnboardingPage(icon: "photo.on.rectangle.angled", title: "Restore older trips from photos",
                       message: "CountryTracker can inspect dates and locations attached to photos. It creates suggestions only—you confirm or edit each one before it becomes travel history.") {
            VStack(spacing: 12) {
                Button {
                    Task { await services.photos.scan(modelContext: modelContext, existingTrips: trips); step = 4 }
                } label: {
                    if services.photos.state == .scanning { ProgressView().tint(.white) }
                    else { Text("Inspect Photo History") }
                }
                .buttonStyle(OnboardingPrimaryButton()).disabled(services.photos.state == .scanning)
                Button("Not now") { step = 4 }.buttonStyle(.bordered)
                if case .denied = services.photos.state {
                    Text("Photo access was denied. You can grant it later from Settings or continue manually.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "checklist").font(.system(size: 54)).foregroundStyle(.blue).frame(maxWidth: .infinity)
                Text("Basic travel setup").font(.largeTitle.bold()).frame(maxWidth: .infinity, alignment: .center)
                Text("Optional — choose what matters now, or configure everything later in Settings.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button { showResidencePicker = true } label: {
                    SetupRow(title: "Main country of residence", code: residenceCountry)
                }.buttonStyle(.plain)
                Button { showCitizenshipPicker = true } label: {
                    SetupRow(title: "Citizenship country", code: citizenshipCountry)
                }.buttonStyle(.plain)
                Toggle("Add Schengen 90 days in 180", isOn: $addSchengen)
                Toggle("Add a 183-day calendar-year rule", isOn: $addResidency)
                VStack(spacing: 12) {
                    Button("Finish setup") { finish(includeSetup: true) }.buttonStyle(OnboardingPrimaryButton())
                    Button("Skip setup") { finish(includeSetup: false) }.buttonStyle(.bordered)
                }.frame(maxWidth: .infinity)
            }.padding(24)
        }
    }

    private func finish(includeSetup: Bool) {
        services.preferences.residenceCountry = residenceCountry
        services.preferences.citizenshipCountry = citizenshipCountry
        if includeSetup && existingRules.isEmpty {
            if addSchengen {
                modelContext.insert(TrackingRule(name: "Schengen 90/180", targetCode: "SCHENGEN", category: .visitor,
                                                 threshold: 90, period: .rolling, windowDays: 180, sortOrder: 0))
            }
            if addResidency, !residenceCountry.isEmpty {
                modelContext.insert(TrackingRule(name: "\(CountryCatalog.name(for: residenceCountry)) tax residency",
                                                 targetCode: residenceCountry, category: .calendarTax,
                                                 threshold: 183, period: .calendarYear, sortOrder: 1))
            }
            try? modelContext.save()
        }
        services.preferences.onboardingCompleted = true
        if services.preferences.automaticTracking { services.location.start() }
    }
}

private struct OnboardingPage<Actions: View>: View {
    let icon: String
    let title: String
    let message: String
    @ViewBuilder let actions: Actions
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: icon).font(.system(size: 70)).foregroundStyle(.blue)
                .accessibilityHidden(true)
            Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text(message).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            actions.frame(maxWidth: .infinity)
        }.padding(28)
    }
}

private struct OnboardingPrimaryButton: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(action: configuration.trigger) {
            configuration.label.frame(maxWidth: .infinity).padding(.vertical, 13)
        }.buttonStyle(.borderedProminent).controlSize(.large)
    }
}

private struct SetupRow: View {
    let title: String
    let code: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(code.isEmpty ? "Not selected" : "\(CountryCatalog.flag(for: code))  \(CountryCatalog.name(for: code))")
                    .foregroundStyle(.primary)
            }
            Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }.padding().background(.background, in: RoundedRectangle(cornerRadius: 14))
    }
}
