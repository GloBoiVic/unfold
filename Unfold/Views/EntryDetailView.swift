import SwiftUI
import UnfoldKit

struct EntryDetailView: View {
    let entry: Entry
    /// Opened from a search result: the player starts at the passage's
    /// moment and the passage is marked in the transcript.
    var startAt: TimeInterval?
    var highlight: QuoteRange?
    @Environment(Journal.self) private var journal
    @Environment(RecordingController.self) private var recording
    @Environment(\.dismiss) private var dismiss
    @State private var player = PlayerController()
    @State private var confirmingDelete = false
    @State private var confirmingRetranscribe = false
    @State private var sharing = false
    @State private var inlinePlayerVisible = true
    /// Each visit opens on the transcript, the record; the summary is one tap away.
    @State private var page = EntryPage.transcript

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.createdAt, format: .dateTime.weekday(.wide).month(.wide).day().year())
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(entry.createdAt, format: .dateTime.hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }

                if entry.status != .interrupted {
                    PlayerView(player: player, disabled: recording.isActive)
                        .onScrollVisibilityChange(threshold: 0.3) { inlinePlayerVisible = $0 }
                }

                transcriptSection
            }
            .padding(20)
        }
        // An inset, not an overlay, so the page can always scroll its last lines above the player.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if entry.status != .interrupted {
                PinnedPlayer(player: player, disabled: recording.isActive, inlinePlayerVisible: inlinePlayerVisible)
            }
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if entry.status != .interrupted {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Share", systemImage: "square.and.arrow.up") {
                        sharing = true
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if entry.status == .transcribed, !entry.hasWordTimings, entry.retranscription == nil {
                        Button("Re-transcribe", systemImage: "waveform") {
                            confirmingRetranscribe = true
                        }
                    }
                    Button("Delete Entry", systemImage: "trash", role: .destructive) {
                        confirmingDelete = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $sharing) {
            ShareEntryView(entry: entry)
        }
        .confirmationDialog("Delete this entry?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Recording and Transcript", role: .destructive) {
                player.stop()
                try? journal.delete(entry)
                dismiss()
            }
        } message: {
            Text("This can't be undone.")
        }
        .confirmationDialog("Re-transcribe this entry?", isPresented: $confirmingRetranscribe, titleVisibility: .visible) {
            Button("Re-transcribe") {
                Task { await journal.retranscribe(entry) }
            }
        } message: {
            Text(entry.summary == nil && !entry.summaryRequested
                ? "Unfold listens to the recording again on this iPhone, so you can follow the words as it plays. The new transcript replaces this one and may read a little differently."
                : "Unfold listens to the recording again on this iPhone, so you can follow the words as it plays. The new transcript replaces this one and may read a little differently. Its summary is removed; you can ask for a new one.")
        }
        .onAppear {
            player.load(journal.audio.url(for: entry.audioFileName), createdAt: entry.createdAt)
            if let startAt, startAt > 0 { player.seek(to: startAt) }
        }
        .onDisappear { player.stop() }
    }

    @ViewBuilder
    private var transcriptSection: some View {
        switch entry.status {
        case .transcribed:
            if let retranscription = entry.retranscription {
                RetranscriptionNote(entry: entry, status: retranscription)
            }
            Picker("Show", selection: $page) {
                ForEach(EntryPage.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.segmented)
            // Your words first. Playback carries on while the summary shows;
            // switching back finds the word being spoken.
            Group {
                switch page {
                case .transcript: transcript
                case .summary: SummaryView(entry: entry)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))
        case .failed:
            VStack(alignment: .leading, spacing: 12) {
                StatusLabel(status: entry.status)
                if let reason = entry.failureReason {
                    Text(reason).font(.callout)
                }
                Button("Retry Transcription") {
                    Task { await journal.retry(entry) }
                }
                .buttonStyle(.borderedProminent)
            }
        case .interrupted:
            VStack(alignment: .leading, spacing: 8) {
                StatusLabel(status: entry.status)
                Text(entry.failureReason ?? "").font(.callout)
            }
        case .recording, .saved, .transcribing:
            StatusLabel(status: entry.status)
        }
    }

    @ViewBuilder
    private var transcript: some View {
        let timeline = entry.wordTimeline
        if timeline.isEmpty && highlight == nil {
            Text(entry.transcript ?? "")
                .font(.body)
                .foregroundStyle(Theme.ink)
                .lineSpacing(5)
                .textSelection(.enabled)
        } else {
            FollowAlongTranscript(
                transcript: entry.transcript ?? "",
                timeline: timeline,
                player: player,
                disabled: recording.isActive,
                highlight: highlight
            )
        }
    }
}

enum EntryPage: CaseIterable {
    case transcript, summary

    var title: String {
        switch self {
        case .transcript: "Transcript"
        case .summary: "Summary"
        }
    }
}

/// The on-device model's few sentences, always marked as written by it, and
/// written only when the person asks. The transcript stays the record and is never changed.
struct SummaryView: View {
    let entry: Entry
    @Environment(Journal.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if entry.summary == nil && !entry.summaryRequested && entry.isRetranscribing {
                // A new transcript is coming; a summary is asked for once it's here.
                Text("You can ask for a summary once re-transcribing finishes.")
                    .font(.callout)
                    .foregroundStyle(Theme.secondaryText)
            } else if entry.summary == nil && !entry.summaryRequested {
                request
            } else {
                Label("Written by on-device AI", systemImage: "apple.intelligence")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                progress
            }
        }
    }

    /// Nothing is summarized until asked: older entries and new ones alike.
    private var request: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apple's on-device model can write a few sentences about this entry. Nothing leaves this iPhone, and your transcript stays as it is.")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
            Button("Summarize", systemImage: "apple.intelligence") {
                Task { await journal.requestSummary(entry) }
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private var progress: some View {
        if !entry.summaryRequested, let summary = entry.summary {
            // Written before summaries were on request; nothing is being written now.
            summaryText(summary)
            if entry.summaryIsPartial { partialNote }
        } else {
            switch entry.summaryStatus {
            case .pending, .summarizing:
                SummaryStatusLabel(status: entry.summaryStatus)
            case .waitingForModel:
                VStack(alignment: .leading, spacing: 6) {
                    SummaryStatusLabel(status: entry.summaryStatus)
                    if let reason = entry.summaryFailureReason {
                        Text(reason).font(.callout).foregroundStyle(Theme.secondaryText)
                    }
                }
            case .failed:
                VStack(alignment: .leading, spacing: 12) {
                    SummaryStatusLabel(status: entry.summaryStatus)
                    if let reason = entry.summaryFailureReason {
                        Text(reason).font(.callout)
                    }
                    Button("Retry Summary") {
                        Task { await journal.retrySummary(entry) }
                    }
                    .buttonStyle(.bordered)
                }
            case .summarized:
                summaryText(entry.summary ?? "")
                if entry.summaryIsPartial { partialNote }
            }
        }
    }

    private var partialNote: some View {
        Label("Apple's on-device model declined part of this entry, so the summary may leave some of it out.", systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
    }

    private func summaryText(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(Theme.ink)
            .lineSpacing(5)
            .textSelection(.enabled)
    }
}

struct SummaryStatusLabel: View {
    let status: SummaryStatus

    var body: some View {
        HStack(spacing: 4) {
            if status.isWorking {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: status.symbol)
            }
            Text(status.label)
        }
        .font(.caption)
        .foregroundStyle(status == .failed ? Theme.attention : Theme.secondaryText)
    }
}

/// Re-transcribing in progress or failed. The current transcript stays below
/// either way, so the person never loses their words.
struct RetranscriptionNote: View {
    let entry: Entry
    let status: RetranscriptionStatus
    @Environment(Journal.self) private var journal

    var body: some View {
        switch status {
        case .requested, .running:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text("Re-transcribing on this iPhone…")
            }
            .font(.caption)
            .foregroundStyle(Theme.secondaryText)
        case .failed:
            VStack(alignment: .leading, spacing: 10) {
                Label("Couldn't re-transcribe", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(Theme.attention)
                Text([entry.retranscriptionFailureReason, "Your transcript wasn't changed."]
                    .compactMap(\.self).joined(separator: " "))
                    .font(.callout)
                Button("Try Again") {
                    Task { await journal.retranscribe(entry) }
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// A compact player pinned to the bottom of the entry page, so a long entry
/// can be paused or scrubbed while the page follows the words. It shows while
/// playing or paused mid-entry, once the player at the top has scrolled away.
struct PinnedPlayer: View {
    let player: PlayerController
    let disabled: Bool
    let inlinePlayerVisible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isShown: Bool {
        !inlinePlayerVisible && player.loadError == nil && (player.isPlaying || player.currentTime > 0)
    }

    var body: some View {
        VStack {
            if isShown {
                PlayerView(player: player, disabled: disabled, compact: true)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .easeInOut(duration: 0.25), value: isShown)
    }
}

struct PlayerView: View {
    let player: PlayerController
    let disabled: Bool
    var compact = false

    var body: some View {
        if let error = player.loadError {
            Label(error, systemImage: "speaker.slash")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
        } else {
            HStack(spacing: 14) {
                Button {
                    player.togglePlay()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(compact ? .body : .title3)
                        .foregroundStyle(Theme.ink)
                        .frame(width: compact ? 44 : 48, height: compact ? 44 : 48)
                        .background(Theme.wash, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

                VStack(spacing: compact ? 0 : 2) {
                    Slider(
                        value: Binding(get: { player.currentTime }, set: { player.seek(to: $0) }),
                        in: 0...max(player.duration, 0.1)
                    )
                    .tint(Theme.secondaryText)
                    .accessibilityLabel("Playback position")
                    .accessibilityValue("\(player.currentTime.clockString) of \(player.duration.clockString)")
                    HStack {
                        Text(player.currentTime.clockString)
                        Spacer()
                        Text(player.duration.clockString)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityHidden(true)
                }
            }
            .padding(compact ? 10 : 14)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))
            .overlay {
                // Lifts the pinned player off the page without a heavy shadow.
                if compact {
                    RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.wash, lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(compact ? 0.08 : 0), radius: 12, y: 4)
            // Keeps the pinned player from taking over the screen at the largest text sizes.
            .dynamicTypeSize(compact ? ...DynamicTypeSize.accessibility2 : ...DynamicTypeSize.accessibility5)
        }
    }
}
