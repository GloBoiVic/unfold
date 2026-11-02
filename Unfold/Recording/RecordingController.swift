import Foundation
import Observation
import UnfoldKit

/// Connects the record button to the recorder and the journal.
@Observable
final class RecordingController {
    let recorder = AudioRecorder()
    private let journal: Journal
    private var currentEntry: Entry?
    private let activity = RecordingActivity()

    var errorMessage: String?
    var micDenied = false
    /// Briefly true after a save, for the "Saved" confirmation.
    var justSaved = false

    init(journal: Journal) {
        self.journal = journal
        recorder.onStateChange = { [weak self] state in
            guard let self else { return }
            activity.show(state, elapsed: recorder.elapsed)
        }
        RecordingCommands.onStop = { [weak self] in self?.stop() }
    }

    var isActive: Bool { recorder.state != .idle }

    func start() async {
        errorMessage = nil
        guard await AudioRecorder.requestPermission() else {
            micDenied = true
            return
        }
        micDenied = false
        PlayerController.recordingWillStart()
        do {
            let entry = try journal.beginEntry()
            currentEntry = entry
            do {
                try recorder.start(writingTo: journal.audio.url(for: entry.audioFileName))
            } catch {
                try? journal.delete(entry)
                currentEntry = nil
                throw error
            }
        } catch {
            errorMessage = "Recording couldn't start. \(error.localizedDescription)"
        }
    }

    func stop() {
        guard let entry = currentEntry else { return }
        let duration = recorder.stop()
        currentEntry = nil
        do {
            if try journal.finishEntry(entry, duration: duration) {
                justSaved = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    justSaved = false
                }
                Task { await journal.processPending() }
            }
        } catch {
            errorMessage = "The recording couldn't be saved. \(error.localizedDescription)"
        }
    }

    func togglePause() {
        if case .paused = recorder.state {
            recorder.resume()
        } else {
            recorder.pause()
        }
    }
}
