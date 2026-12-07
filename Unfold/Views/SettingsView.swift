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
    @Environment(ExploreSearch.self) private var search
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system.rawValue

    @State private var speechStatus = "Checking…"
    @State private var speechReady: Bool?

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
                    row("Search by meaning", meaningText, ok: [.notChecked, .downloading].contains(search.meaning) ? nil : search.meaning == .ready)
                        .listRowBackground(Theme.surface)
                } header: {
                    Text("On-device check")
                } footer: {
                    Text("All run on this iPhone. Nothing is sent anywhere. The language model is only used for summaries you ask for. Searching by meaning uses Apple's language files, which iOS downloads when you open Explore once you have a transcribed entry (Unfold asks again on later visits until they're there), as it does the speech model; until then, search matches your words.")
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

    private var meaningText: String {
        switch search.meaning {
        case .notChecked: "Checked when you open Explore."
        case .downloading: "iOS is downloading Apple's language files. Search matches your words meanwhile."
        case .ready: "Ready"
        case .wordsOnly(.assetsUnavailable): "Language files not downloaded yet. Search matches your words."
        case .wordsOnly(.language): "Not available in this language. Search matches your words."
        case .wordsOnly(.failed): "Couldn't start. Search matches your words."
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
}
