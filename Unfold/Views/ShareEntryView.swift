import SwiftUI
import UnfoldKit

/// Shares one entry through the iOS share sheet. Unfold sends nothing itself:
/// the files only go where the person picks, and the temporary copies are
/// removed when this sheet closes.
struct ShareEntryView: View {
    let entry: Entry
    @Environment(Journal.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @State private var includeAudio = false
    @State private var export: PreparedExport?
    @State private var failed = false

    private let exporter = EntryExporter()

    private var hasAudio: Bool { journal.audio.fileExists(entry.audioFileName) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Unfold shares through the iOS share sheet. Nothing is sent until you choose where it goes.")
                        .font(.callout)
                        .foregroundStyle(Theme.secondaryText)

                    VStack(alignment: .leading, spacing: 0) {
                        fileRow(
                            symbol: "doc.text",
                            title: "Transcript",
                            detail: "Date, time, length and your words, as a Markdown file"
                        )
                        if hasAudio {
                            Divider().padding(.leading, 56)
                            Toggle(isOn: $includeAudio) {
                                fileLabel(
                                    symbol: "waveform",
                                    title: "Voice recording",
                                    detail: "The audio, as an m4a file (\(entry.duration.clockString))"
                                )
                            }
                            .tint(Theme.accent)
                            .padding(16)
                        }
                    }
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))

                    if failed {
                        Label("Couldn't get the files ready.", systemImage: "exclamationmark.circle")
                            .font(.callout)
                            .foregroundStyle(Theme.attention)
                    }

                    if let export {
                        ShareLink(items: export.files) {
                            Label("Share…", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.ink)
                        .background(Theme.wash, in: Capsule())
                    }
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle("Share Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        // Rewrites the files when the audio choice changes, and removes the old ones.
        .task(id: includeAudio) { prepare() }
        .onDisappear { discard() }
    }

    private func prepare() {
        do {
            let next = try exporter.prepare(entry, audio: journal.audio, includeAudio: includeAudio && hasAudio)
            // The button stays put while the files change underneath it.
            export?.cleanUp()
            export = next
            failed = false
        } catch {
            discard()
            failed = true
        }
    }

    private func discard() {
        export?.cleanUp()
        export = nil
    }

    private func fileRow(symbol: String, title: String, detail: String) -> some View {
        fileLabel(symbol: symbol, title: title, detail: detail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
    }

    private func fileLabel(symbol: String, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.ink)
                .frame(width: 42, height: 42)
                .background(Theme.wash, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
