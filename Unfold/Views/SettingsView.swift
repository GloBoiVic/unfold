import FoundationModels
import Speech
import SwiftUI
import UnfoldKit

/// Appearance, the Face ID lock, and whether the on-device AI pieces are ready on this iPhone.
/// Uses only the on-device model (`SystemLanguageModel.default`); there is no cloud fallback.
struct SettingsView: View {
    @Environment(Journal.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppLock.self) private var lock
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system.rawValue

    @State private var speechStatus = "Checking…"
    @State private var speechReady: Bool?
    @State private var modelTestResult: String?
    @State private var modelTestRunning = false
    @State private var summaryStats: [(date: Date, stats: SummaryStats)] = []

    private let model = SystemLanguageModel.default

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("System follows your iPhone.")
                }

                Section {
                    Toggle("Lock with Face ID", isOn: lockBinding)
                        .disabled(!lock.isAvailable && !lock.isEnabled)
                        .listRowBackground(Theme.surface)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text(lockFooter)
                }
                // Reading the phase makes this refresh after a trip to Settings.
                .id(scenePhase)

                Section {
                    row("Speech transcription", speechStatus, ok: speechReady)
                        .listRowBackground(Theme.surface)
                    row("On-device language model", modelAvailabilityText, ok: modelAvailable)
                        .listRowBackground(Theme.surface)
                } header: {
                    Text("On-device check")
                } footer: {
                    Text("Both run on this iPhone. Nothing is sent anywhere.")
                }

                Section {
                    Button(modelTestRunning ? "Running…" : "Test on-device model") {
                        Task { await runModelTest() }
                    }
                    .disabled(!modelAvailable || modelTestRunning)
                    .listRowBackground(Theme.surface)
                    if let modelTestResult {
                        Text(modelTestResult)
                            .font(.callout)
                            .textSelection(.enabled)
                            .listRowBackground(Theme.surface)
                    }
                } footer: {
                    Text("Runs one fictional sentence. Works offline.")
                }

                Section {
                    if summaryStats.isEmpty {
                        Text("No summaries yet.")
                            .foregroundStyle(Theme.secondaryText)
                            .listRowBackground(Theme.surface)
                    }
                    ForEach(summaryStats.indices, id: \.self) { index in
                        SummaryStatsRow(date: summaryStats[index].date, stats: summaryStats[index].stats)
                            .listRowBackground(Theme.surface)
                    }
                } header: {
                    Text("Summary check")
                } footer: {
                    Text("Counts for the five newest summaries, to explain a short one. No journal text is shown.")
                }

                Section("Storage") {
                    row(
                        "Included in backups",
                        journal.audio.isIncludedInBackups ? "Yes (default)" : "No",
                        ok: nil
                    )
                    .listRowBackground(Theme.surface)
                    row("iOS", UIDevice.current.systemVersion, ok: nil)
                        .listRowBackground(Theme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await checkSpeech() }
            .task { summaryStats = journal.recentSummaryStats() }
        }
    }

    private var lockBinding: Binding<Bool> {
        Binding(
            get: { lock.isEnabled },
            set: { turnOn in
                if turnOn {
                    Task { await lock.enable() }
                } else {
                    lock.disable()
                }
            }
        )
    }

    private var lockFooter: String {
        if lock.isAvailable {
            return "Locks when you leave. Recording keeps going."
        }
        if lock.isEnabled {
            return "No passcode set. Unfold stays open."
        }
        return "No passcode set. Add one in the iPhone Settings app."
    }

    private func row(_ title: String, _ value: String, ok: Bool?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            if let ok {
                Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(ok ? .green : Theme.attention)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(value)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private var modelAvailable: Bool {
        model.availability == .available
    }

    private var modelAvailabilityText: String {
        switch model.availability {
        case .available:
            "Available"
        case .unavailable(.deviceNotEligible):
            "Apple Intelligence isn't supported."
        case .unavailable(.appleIntelligenceNotEnabled):
            "Turn on Apple Intelligence in Settings."
        case .unavailable(.modelNotReady):
            "Still downloading. Try again later."
        case .unavailable:
            "Unavailable"
        }
    }

    private func checkSpeech() async {
        guard let locale = await SpeechAnalyzerTranscriber.supportedLocale() else {
            speechStatus = "Language not supported."
            speechReady = false
            return
        }
        let language = locale.identifier
        switch await SpeechAnalyzerTranscriber.modelStatus() {
        case .installed:
            speechStatus = "Ready (\(language))"
            speechReady = true
        case .supported, .downloading:
            speechStatus = "Supported (\(language)). Downloads on first use."
            speechReady = true
        default:
            speechStatus = "Not supported (\(language))"
            speechReady = false
        }
    }

    private func runModelTest() async {
        modelTestRunning = true
        defer { modelTestRunning = false }
        let session = LanguageModelSession(
            model: model,
            instructions: "You organize journal passages. Answer briefly and only from the text."
        )
        let start = Date.now
        do {
            let response = try await session.respond(
                to: "Fictional passage: \"I keep meaning to fix the bike chain before the weekend.\" What does the speaker intend to do? Answer in under ten words."
            )
            let seconds = Date.now.timeIntervalSince(start)
            modelTestResult = "\(response.content)\n\nAnswered on device in \(String(format: "%.1f", seconds)) s."
        } catch {
            modelTestResult = "The model couldn't answer: \(error.localizedDescription)"
        }
    }
}

/// How one summary was written, in counts only.
private struct SummaryStatsRow: View {
    let date: Date
    let stats: SummaryStats

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(date, format: .dateTime.month(.abbreviated).day().hour().minute())
            Group {
                Text("\(stats.words.formatted()) words, \(stats.parts == 1 ? "1 request" : "\(stats.parts) parts"), up to \(stats.target) sentences\(stats.combined ? ", combined" : "")")
                Text("Written \(stats.written), kept \(stats.kept). Dropped: \(stats.droppedForNames) for names, \(stats.droppedForWording) for wording, \(stats.cutForLength) over length. Declined parts: \(stats.declinedParts). \(String(format: "%.1f", stats.seconds)) s.")
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
        }
    }
}
