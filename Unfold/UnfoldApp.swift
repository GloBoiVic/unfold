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
        do {
            container = try Persistence.makeContainer()
            let journal = Journal(
                container: container,
                audio: try AudioStore.appDefault(),
                transcriber: SpeechAnalyzerTranscriber()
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

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(journal)
                .environment(recording)
                .task { await journal.processPending() }
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await journal.processPending() }
            }
        }
    }
}

/// Asks iOS for a little extra time so a transcription can finish if the
/// person switches apps. Unfinished work resumes on next launch either way.
final class BackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        guard identifier == .invalid else { return }
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Transcription") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
