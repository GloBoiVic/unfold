import SwiftData
import SwiftUI
import UIKit
import UnfoldKit

@main
struct UnfoldApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var journal: Journal
    @State private var recording: RecordingController
    @State private var search: ExploreSearch
    @State private var lock = AppLock()
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system.rawValue
    private let lockCover = LockCover()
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
                summarizer: FoundationModelsSummarizer()
            )
            // Files from a share the app quit in the middle of; nothing is sharing yet.
            EntryExporter().removeAll()
            // Finish crash recovery before anything else touches the journal.
            try journal.recoverInterruptedWork()
            let background = backgroundTask
            journal.onProcessingStarted = { background.begin() }
            journal.onProcessingFinished = { background.end() }
            _journal = State(initialValue: journal)
            // The index lives in Caches. If that folder can't be made, search
            // still works for this launch from an index kept in memory.
            let engine = SearchEngine(location: try? SearchEngine.defaultLocation())
            _search = State(initialValue: ExploreSearch(journal: journal, engine: engine))
            _recording = State(initialValue: RecordingController(journal: journal))
        } catch {
            fatalError("Unfold couldn't open its on-device storage: \(error)")
        }
    }

    /// Apple Intelligence can finish downloading while the app is open.
    /// Check now and then so requested summaries waiting for it are written without a relaunch.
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
                .onChange(of: appearance, initial: true) { _, stored in
                    AppearanceMode(stored: stored).apply()
                }
                // Covers the first frame; the cover window handles sheets and dialogs.
                .overlay {
                    if lock.isCovered {
                        LockScreenView()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .environment(journal)
                .environment(recording)
                .environment(lock)
                .environment(search)
                .onChange(of: lock.isCovered, initial: true) { _, covered in
                    lockCover.update(covered: covered, lock: lock, recording: recording)
                }
                .task { await journal.processPending() }
                // Catches anything the index missed: entries changed or deleted while it wasn't running.
                .task { search.syncAll() }
                .task { await resumeWhenModelIsReady() }
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: lock.sceneChanged(to: .active)
            case .inactive: lock.sceneChanged(to: .inactive)
            case .background: lock.sceneChanged(to: .background)
            @unknown default: break
            }
            if phase == .active {
                Task { await journal.processPending() }
            }
        }
    }
}

/// Asks iOS for a little extra time so transcribing or summarizing can finish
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
