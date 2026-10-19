import SwiftData
import SwiftUI
import UnfoldKit

/// Every recording, newest first, grouped by day.
struct JournalView: View {
    @Query(sort: \Entry.createdAt, order: .reverse) private var entries: [Entry]
    @State private var showingDeviceCheck = false

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "Nothing here yet",
                        systemImage: "book.closed",
                        description: Text("Your recordings will appear here, one entry per recording.")
                    )
                } else {
                    List {
                        ForEach(days, id: \.day) { group in
                            Section(dayTitle(group.day)) {
                                ForEach(group.entries) { entry in
                                    NavigationLink(value: entry.id) {
                                        EntryRow(entry: entry)
                                    }
                                    .listRowBackground(Theme.surface)
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Theme.background)
            .navigationTitle("Journal")
            .navigationDestination(for: UUID.self) { id in
                if let entry = entries.first(where: { $0.id == id }) {
                    EntryDetailView(entry: entry)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingDeviceCheck = true
                    } label: {
                        Image(systemName: "checkmark.shield")
                    }
                    .accessibilityLabel("On-device check")
                }
            }
            .sheet(isPresented: $showingDeviceCheck) {
                DeviceCheckView()
            }
        }
    }

    private var days: [(day: Date, entries: [Entry])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.createdAt) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }
}

private struct EntryRow: View {
    let entry: Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entry.createdAt, format: .dateTime.hour().minute())
                    .font(.subheadline.weight(.semibold))
                Text(entry.duration.clockString)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                if entry.status != .transcribed {
                    StatusLabel(status: entry.status)
                } else if entry.analysisStatus != .analyzed {
                    AnalysisStatusLabel(status: entry.analysisStatus)
                }
            }
            if let transcript = entry.transcript {
                Text(transcript)
                    .font(.body)
                    .lineLimit(2)
                    .foregroundStyle(.primary.opacity(0.85))
            }
            if !entry.themes.isEmpty {
                ThemeChips(themes: entry.themes, limit: 3, compact: true)
            }
        }
        .padding(.vertical, 4)
    }
}

struct StatusLabel: View {
    let status: EntryStatus

    var body: some View {
        HStack(spacing: 4) {
            if status == .transcribing {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: status.symbol)
            }
            Text(status.label)
        }
        .font(.caption)
        .foregroundStyle(status.isProblem ? Theme.attention : Theme.secondaryText)
    }
}
