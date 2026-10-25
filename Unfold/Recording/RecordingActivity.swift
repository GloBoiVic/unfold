import ActivityKit
import Foundation

/// Mirrors the recorder on the lock screen and in the Dynamic Island.
/// Local updates only: no push tokens, nothing leaves the device.
final class RecordingActivity {
    private typealias Live = Activity<RecordingActivityAttributes>

    /// Kept as an ID: `Activity` isn't Sendable, so each step looks it up afresh.
    private var activityID: String?
    /// ActivityKit calls are async; chaining them keeps updates in order.
    private var queue: Task<Void, Never>?

    init() {
        // Created before any recording can start, so anything showing now was
        // left behind when the app was killed mid-recording.
        let leftovers = Live.activities.map(\.id)
        if !leftovers.isEmpty {
            enqueue {
                for id in leftovers {
                    await Self.find(id)?.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    func show(_ state: AudioRecorder.State, elapsed: TimeInterval) {
        let now = Date.now
        switch state {
        case .idle:
            end()
        case .recording:
            present(.init(timerStart: now - elapsed, pausedAt: nil))
        case .paused:
            present(.init(timerStart: now - elapsed, pausedAt: now))
        }
    }

    private func present(_ state: RecordingActivityAttributes.ContentState) {
        let content = ActivityContent(state: state, staleDate: nil)
        if let activityID {
            enqueue { await Self.find(activityID)?.update(content) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Recording works the same without it, so a refusal is not an error.
        activityID = try? Live.request(
            attributes: RecordingActivityAttributes(),
            content: content,
            pushType: nil
        ).id
    }

    private func end() {
        guard let activityID else { return }
        self.activityID = nil
        enqueue { await Self.find(activityID)?.end(nil, dismissalPolicy: .immediate) }
    }

    private func enqueue(_ work: @escaping () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }

    nonisolated private static func find(_ id: String) -> Live? {
        Live.activities.first { $0.id == id }
    }
}
