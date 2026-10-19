import SwiftData
import SwiftUI
import UIKit
import UnfoldKit

@main
struct UnfoldApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var journal: Journal
    @State private var recording: RecordingController
    private let container: ModelContainer
    private var backgroundTask = BackgroundTime()

    init() {
        Theme.styleNavigationBars()
        do {
            container = try Persistence.makeContainer()
            let journal = Journal(
                container: container,
                audio: try AudioStore.appDefault(),
                transcriber: SpeechAnalyzerTranscriber(),
                extractor: FoundationModelsExtractor()
            )
            // Finish crash recovery before anything else touches the journal.
            try journal.recoverInterruptedWork()
            let background = backgroundTask
            journal.onProcessingStarted = { background.begin() }
            journal.onProcessingFinished = { background.end() }
            _journal = State(initialValue: journal)
            _recording = State(initialValue: RecordingController(journal: journal))
        } catch {
            fatalError("Unfold couldn't open its on-device storage: \(error)")
        }
    }

    /// Apple Intelligence can finish downloading while the app is open.
    /// Check now and then so waiting entries are organized without a relaunch.
    private func resumeWhenModelIsReady() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            if journal.hasEntriesWaitingForModel {
                await journal.processPending()
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(journal)
                .environment(recording)
                .task { await journal.processPending() }
                .task { await resumeWhenModelIsReady() }
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await journal.processPending() }
            }
        }
    }
}

/// Asks iOS for a little extra time so transcribing or organizing can finish
/// if the person switches apps. Unfinished work resumes on next launch either way.
final class BackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        guard identifier == .invalid else { return }
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Processing") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
