<div align="center">

# CountryTracker

**Know your travel days—private, flexible, and built for real-world rules.**

[![Swift](https://img.shields.io/badge/Swift-5.0-F05138?logo=swift&logoColor=white)](https://www.swift.org/)
[![Platform](https://img.shields.io/badge/Platform-iOS%2026.5%2B-000000?logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![UI](https://img.shields.io/badge/UI-SwiftUI-007AFF?logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![Data](https://img.shields.io/badge/Data-SwiftData-5856D6)](https://developer.apple.com/xcode/swiftdata/)
[![Tests](https://img.shields.io/badge/Tests-16%20Passing-34C759)](#testing)
[![License](https://img.shields.io/badge/License-MIT-34C759)](LICENSE)

Record your travel → track the rules that matter → plan future trips with confidence.

</div>

## Overview

CountryTracker is a native iPhone app for recording international travel and
counting the calendar days that matter for visa limits, tax residency,
citizenship presence, maximum-absence requirements, and custom travel rules.

It supports manual entry, significant-location-change tracking, optional photo
metadata restoration, uncertain-day review, regional aggregation, future-trip
simulation, and Home and Lock Screen widgets. Travel history and preferences
stay on the device; no account or subscription is required.

> [!IMPORTANT]
> CountryTracker provides informational calculations, not legal advice.
> Immigration, visa, tax, residency, and citizenship rules can vary by person,
> jurisdiction, and date. Verify important decisions with official authorities
> or a qualified professional.

## Features

- **Flexible travel history** — Add same-day, multi-day, ongoing, transit,
  overflight, and uncertain trips with arrival and departure times.
- **Automatic country detection** — Use significant location changes to build a
  private travel timeline while preserving manual corrections.
- **Optional photo restoration** — Inspect local photo dates and locations to
  propose older trips for review; nothing is accepted automatically.
- **Calendar-day calculation engine** — Count unique local dates with stable
  arrival and departure time-zone identities.
- **Schengen support** — Combine qualifying countries into one regional
  90-in-180 calculation without double-counting border-crossing days.
- **Custom rules** — Configure maximum or minimum goals, rolling windows,
  calendar years, fixed periods, boundary-day behavior, transit treatment,
  uncertainty policies, and warning thresholds.
- **Custom regions** — Group any set of countries into a single rule target.
- **Rule explanations** — Inspect the calculation window, included trips,
  counted dates, excluded dates, uncertain evidence, and status reasoning.
- **Travel planner** — Simulate a future trip, see projected usage or overage,
  identify the threshold date, and find a safer arrival date.
- **Conflict resolution** — Detect overlapping records and choose whether to
  replace overlapping portions or preserve uncertain multi-country travel.
- **History tools** — Edit, split, merge, correct, exclude, or delete trips and
  immediately recalculate every dependent rule and statistic.
- **List and calendar views** — Browse travel by year or inspect flags, review
  indicators, and recorded countries on a monthly calendar.
- **Travel statistics** — View countries visited, trip totals, unique travel
  days, and top countries for common or custom date ranges.
- **Uncertain-day review** — Resolve incomplete location evidence and process
  photo-derived suggestions individually.
- **Dashboard and Lock Screen widgets** — Show current country, current stay,
  urgent rules, upcoming limits, statistics, calendars, and review counts.
- **Widget privacy controls** — Redact country names, use generic labels, show
  numerical counts only, hide warnings, or disable selected widget content.
- **Local-first privacy** — No login, cloud account, advertising SDK, or
  analytics SDK is required.

## How It Works

```text
Add or detect travel history
             │
             ▼
Normalize trips into unique local calendar days
             │
             ▼
Apply country, region, period, and inclusion rules
             │
             ▼
Review totals, warnings, and uncertain evidence
             │
             ▼
Simulate future trips and update widgets
```

Trips are stored with SwiftData. The calculation engine converts each trip to
canonical calendar dates using its recorded arrival and departure time zones,
then applies the selected rule window and counting policy. Overlapping dates in
the same region are counted once. Excluded, uncertain, transit, and boundary
days remain inspectable so results are explainable rather than opaque.

The app and widget extension exchange a compact snapshot through an App Group.
WidgetKit controls the exact refresh schedule, while the app requests updates
when trips, rules, or widget privacy preferences change.

## Widgets

CountryTracker includes six configurable widgets:

- **Travel Compliance** — A selected rule, several urgent rules, or a complete
  dashboard depending on widget size.
- **Current Country** — The most recently confirmed country, current stay, and
  relevant rule total.
- **Upcoming Limit** — The most urgent or manually selected travel rule.
- **Travel Statistics** — Countries, trips, travel days, and most-visited
  country for the current year.
- **Travel Calendar** — A compact monthly calendar with travel and uncertainty
  indicators.
- **Uncertain Days** — The number of travel dates that still need review.

Home Screen widgets support small, medium, and large layouts where appropriate.
Lock Screen widgets support inline, circular, and rectangular families.
Tapping a widget deep-links to the relevant rule, calendar, review screen, or
trip action.

## Requirements

- Xcode 26.5 or later
- iOS 26.5 or later
- An Apple Development team for installation on a physical device
- App Group capability configured for both the app and widget targets
- Location and photo permissions only for the optional features that use them

Manual travel entry and all rule calculations remain available when location
or photo access is declined.

## Getting Started

1. Clone or fork the repository.
2. Open `CountryTracker.xcodeproj` in Xcode.
3. Select the **CountryTracker** app target.
4. Choose your Apple Development team under **Signing & Capabilities**.
5. Repeat the signing setup for the **CountryTrackerWidgets** target.
6. Replace the app and widget bundle identifiers with identifiers registered to
   your team.
7. Replace the App Group identifier and enable the same group for both targets.
8. Select an iPhone or simulator, then build and run.

When changing the App Group identifier, keep it identical in:

- `CountryTracker/CountryTracker.entitlements`
- `CountryTrackerWidgets/CountryTrackerWidgets.entitlements`
- `CountryTracker/AppServices.swift`
- `CountryTrackerWidgets/WidgetModels.swift`

You can verify a Simulator build from the command line:

```bash
xcodebuild \
  -project "CountryTracker.xcodeproj" \
  -scheme "CountryTracker" \
  -sdk iphonesimulator \
  -configuration Debug \
  build
```

New installations begin with an empty travel history. Onboarding lets users
continue with manual tracking without granting location or photo access.

## Project Structure

| Path | Responsibility |
| --- | --- |
| `CountryTracker/CountryTrackerApp.swift` | App entry point and SwiftData container |
| `CountryTracker/ContentView.swift` | Root routing, tabs, deep links, tracking updates, and widget refreshes |
| `CountryTracker/DomainModels.swift` | Trips, rules, regions, suggestions, statuses, and country catalog |
| `CountryTracker/DayCountingEngine.swift` | Calendar-day normalization, rule evaluation, planning, and conflicts |
| `CountryTracker/AppServices.swift` | Preferences, location tracking, photo restoration, and widget snapshots |
| `CountryTracker/OnboardingView.swift` | First-run privacy and setup flow |
| `CountryTracker/HomeView.swift` | Dashboard, date filters, rule cards, statistics, and top countries |
| `CountryTracker/HistoryView.swift` | Trip list and monthly travel calendar |
| `CountryTracker/TripViews.swift` | Trip creation, editing, details, splitting, merging, and deletion |
| `CountryTracker/RuleViews.swift` | Rule details, templates, editing, duplication, and management |
| `CountryTracker/TravelPlannerView.swift` | Future-trip simulation and safer-date guidance |
| `CountryTracker/ReviewViews.swift` | Uncertain-day and photo-suggestion review |
| `CountryTracker/CountrySummaryView.swift` | Per-country totals, visits, and calendar history |
| `CountryTracker/CustomRegionsView.swift` | User-defined country groups |
| `CountryTracker/SettingsView.swift` | Tracking, history, rules, preferences, privacy, and help |
| `CountryTrackerWidgets/` | WidgetKit extension, App Intent configuration, and layouts |
| `CountryTrackerTests/` | Calculation, persistence, mutation, time-zone, and preference tests |
| `CountryTrackerUITests/` | Permission-free onboarding and end-to-end app journeys |

## Calculation Model

CountryTracker counts calendar dates rather than 24-hour blocks. Depending on
the rule, a result can include or exclude:

- Arrival and departure days
- Airport transit
- Uncertain or incomplete evidence
- Manually excluded trips
- Countries outside a target for maximum-absence calculations
- Multiple countries that belong to the same configured region

Supported periods include rolling windows, calendar years, and fixed date
ranges. Supported goals include maximum-day limits and minimum-presence
requirements. Every result exposes its calculation window and contributing
dates for review.

## Privacy

CountryTracker is local-first:

- No account or sign-in is required.
- No subscription or in-app purchase is required.
- No analytics or advertising SDK is included.
- Trips, rules, custom regions, suggestions, and preferences stay on device.
- Location monitoring uses Apple's significant-location-change service when
  enabled.
- Photo restoration reads available date and location metadata only after the
  user grants access.
- Photo-derived trips remain suggestions until the user accepts them.
- The app and widgets exchange only a local snapshot through their shared App
  Group container.
- Users can clear travel history or delete all personal information from
  Settings.

Review these guarantees before distributing a modified build, especially when
adding analytics, cloud synchronization, crash reporting, external geocoding,
or third-party data services.

## Testing

The automated acceptance suite currently contains 13 unit tests and three UI
journeys. It covers:

- Exact Schengen 83-, 90-, and 92-day scenarios
- Rolling-window expiry boundaries
- Regional de-duplication
- Arrival, departure, same-day, ongoing, transit, and overflight behavior
- Uncertain evidence and manual exclusions
- Calendar-year, rolling, minimum-presence, and maximum-absence rules
- Leap-year and time-zone stability
- Future-trip overage and threshold dates
- Custom fixed regions and immediate edit/delete recalculation
- SwiftData persistence and display preferences
- Manual onboarding without accounts or permissions
- Dashboard, rule, history, calendar, and settings navigation
- End-to-end trip creation, editing, and deletion

Run the complete suite on an available iPhone Simulator:

```bash
xcodebuild \
  -project "CountryTracker.xcodeproj" \
  -scheme "CountryTracker" \
  -destination "platform=iOS Simulator,name=iPhone 17" \
  -parallel-testing-enabled NO \
  test
```

UI tests use an in-memory SwiftData store and explicit launch arguments. Test
fixtures are never inserted into a normal app launch.

## Known Limitations

- CountryTracker is an informational organizer, not a substitute for official
  legal, immigration, or tax guidance.
- Automatic tracking depends on iOS significant-location updates and may not
  capture every short visit or border crossing.
- Photo restoration depends on photos containing usable date and location
  metadata.
- Widget refresh timing is controlled by iOS and may not be immediate.
- Travel history does not currently synchronize between devices.
- The interface is currently available in English only.

## Contributing

Contributions are welcome. Bug fixes, calculation tests, accessibility
improvements, localization, documentation, and focused feature proposals are
especially useful.

1. Search existing issues before opening a new one.
2. Fork the repository and create a focused branch.
3. Keep changes scoped and follow the existing SwiftUI style.
4. Add or update tests for calculation behavior and affected workflows.
5. Build the app and run the relevant test suite.
6. Open a pull request describing the problem, approach, and verification.

For substantial calculation or architecture changes, open an issue before
investing in a large implementation.

Please do not commit:

- Personal signing identifiers or provisioning profiles
- User-specific Xcode data such as `xcuserdata`
- Apple signing certificates or private keys
- Generated build output or Derived Data
- Location, photo, or travel-history exports containing personal information

## License

CountryTracker source code is available under the [MIT License](LICENSE).

Unless stated otherwise, contributions submitted to this repository are
licensed under the same MIT terms.

---

<div align="center">

Built with SwiftUI, SwiftData, Core Location, Photos, MapKit, and WidgetKit.

</div>
