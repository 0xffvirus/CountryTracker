//
//  CountryTrackerApp.swift
//  CountryTracker
//
//  Created by Bahaa on 18/02/1448 AH.
//

import SwiftUI
import SwiftData

@main
struct CountryTrackerApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Trip.self,
            TrackingRule.self,
            CustomRegion.self,
            PhotoTripSuggestion.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: ProcessInfo.processInfo.arguments.contains("-ui-testing"))

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    init() {
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            UserDefaults.standard.set(ProcessInfo.processInfo.arguments.contains("-ui-testing-onboarded"), forKey: "onboardingCompleted")
            UserDefaults.standard.set(false, forKey: "automaticTracking")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
