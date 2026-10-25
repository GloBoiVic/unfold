import SwiftUI
import UnfoldKit

struct EntryDetailView: View {
    let entry: Entry
    @Environment(Journal.self) private var journal
    @Environment(RecordingController.self) private var recording
    @Environment(\.dismiss) private var dismiss
    @State private var player = PlayerController()
    @State private var confirmingDelete = false
    @State private var confirmingRetranscribe = false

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
                }

                transcriptSection
            }
            .padding(20)
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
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
            Text("Unfold listens to the recording again on this iPhone, so you can follow the words as it plays. The new transcript replaces this one and may read a little differently. The entry is then organized again.")
        }
        .onAppear { player.load(journal.audio.url(for: entry.audioFileName)) }
        .onDisappear { player.stop() }
    }

    @ViewBuilder
    private var transcriptSection: some View {
        switch entry.status {
        case .transcribed:
            if let retranscription = entry.retranscription {
                RetranscriptionNote(entry: entry, status: retranscription)
            }
            // Your words first; what Unfold noticed comes after, and can be folded away.
            transcript
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))
            NoticedCard(entry: entry)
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
        if timeline.isEmpty {
            Text(highlightedTranscript(entry.transcript ?? "", passages: entry.passages))
                .font(.body)
                .foregroundStyle(Theme.ink)
                .lineSpacing(5)
                .textSelection(.enabled)
        } else {
            FollowAlongTranscript(
                transcript: entry.transcript ?? "",
                passages: entry.passages,
                timeline: timeline,
                player: player,
                disabled: recording.isActive
            )
        }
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

struct PlayerView: View {
    let player: PlayerController
    let disabled: Bool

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
                        .font(.title3)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 48, height: 48)
                        .background(Theme.wash, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

                VStack(spacing: 2) {
                    Slider(
                        value: Binding(get: { player.currentTime }, set: { player.seek(to: $0) }),
                        in: 0...max(player.duration, 0.1)
                    )
                    .tint(Theme.secondaryText)
                    HStack {
                        Text(player.currentTime.clockString)
                        Spacer()
                        Text(player.duration.clockString)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                }
            }
            .padding(14)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))
        }
    }
}
