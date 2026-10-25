import FoundationModels
import Speech
import SwiftUI
import UnfoldKit

/// Shows whether the on-device AI pieces are ready on this iPhone.
/// Uses only the on-device model (`SystemLanguageModel.default`); there is no cloud fallback.
struct DeviceCheckView: View {
    @Environment(Journal.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppLock.self) private var lock

    @State private var speechStatus = "Checking…"
    @State private var speechReady: Bool?
    @State private var modelTestResult: String?
    @State private var modelTestRunning = false

    private let model = SystemLanguageModel.default

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Lock with Face ID", isOn: lockBinding)
                        .disabled(!lock.isAvailable && !lock.isEnabled)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text(lockFooter)
                }
                // Reading the phase makes this refresh after a trip to Settings.
                .id(scenePhase)

                Section {
                    row("Speech transcription", speechStatus, ok: speechReady)
                    row("On-device language model", modelAvailabilityText, ok: modelAvailable)
                } footer: {
                    Text("Both run entirely on this iPhone. Unfold contains no code that sends your recordings or text anywhere.")
                }

                Section {
                    Button(modelTestRunning ? "Running…" : "Run on-device model test") {
                        Task { await runModelTest() }
                    }
                    .disabled(!modelAvailable || modelTestRunning)
                    if let modelTestResult {
                        Text(modelTestResult)
                            .font(.callout)
                            .textSelection(.enabled)
                    }
                } footer: {
                    Text("Sends one fictional sentence to the on-device model. Works in airplane mode.")
                }

                Section("Storage") {
                    row(
                        "Included in iPhone backups",
                        journal.audio.isIncludedInBackups ? "Yes (iOS default)" : "No",
                        ok: nil
                    )
                    row("iOS", UIDevice.current.systemVersion, ok: nil)
                }
            }
            .navigationTitle("On-device check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await checkSpeech() }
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
            return "Unfold locks when you leave it and opens with Face ID or your iPhone passcode. A recording in progress keeps going."
        }
        if lock.isEnabled {
            return "Face ID and a passcode aren't set up on this iPhone, so Unfold stays open for now. It locks again once a passcode is set."
        }
        return "Face ID and a passcode aren't set up on this iPhone. Set a passcode in Settings to lock Unfold."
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
            "This iPhone doesn't support Apple Intelligence."
        case .unavailable(.appleIntelligenceNotEnabled):
            "Turn on Apple Intelligence in Settings."
        case .unavailable(.modelNotReady):
            "The model is still downloading. Try again later."
        case .unavailable:
            "Unavailable"
        }
    }

    private func checkSpeech() async {
        guard let locale = await SpeechAnalyzerTranscriber.supportedLocale() else {
            speechStatus = "This language isn't supported."
            speechReady = false
            return
        }
        let language = locale.identifier
        switch await SpeechAnalyzerTranscriber.modelStatus() {
        case .installed:
            speechStatus = "Ready (\(language))"
            speechReady = true
        case .supported, .downloading:
            speechStatus = "Supported (\(language)). The model downloads once on first use."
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
