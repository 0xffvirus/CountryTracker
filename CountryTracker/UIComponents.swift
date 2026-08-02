import SwiftUI

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.045), radius: 10, y: 4)
    }
}

struct EmptyActionView: View {
    let icon: String
    let title: String
    let message: String
    let actionTitle: String?
    var action: (() -> Void)?
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 32)).foregroundStyle(.blue)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity).padding(24)
        .accessibilityElement(children: .combine)
    }
}

struct StatusPill: View {
    let status: RuleStatus
    var color: Color {
        switch status {
        case .overstay, .reached: .red
        case .approaching, .insufficient, .atRisk: .orange
        case .completed: .green
        case .paused, .empty: .gray
        case .safe: .blue
        }
    }
    var body: some View {
        Text(status.rawValue)
            .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(color).background(color.opacity(0.12), in: Capsule())
            .accessibilityLabel("Status: \(status.rawValue)")
    }
}

struct LabeledValue: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium))
        }
    }
}

extension Date {
    func formattedDay() -> String { formatted(date: .abbreviated, time: .omitted) }
}

extension View {
    func appBackground() -> some View {
        background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }
}
