import AVFoundation
import Observation

/// Records one take to a file. Adapted from DailyVox's AudioRecorder
/// (MIT license, see THIRD_PARTY_NOTICES.md), without live captions.
@Observable
final class AudioRecorder {
    enum State: Equatable {
        case idle
        case recording
        /// Paused by the user or by a phone call / Siri / alarm.
        case paused(byInterruption: Bool)
    }

    private(set) var state: State = .idle {
        didSet { if state != oldValue { onStateChange?(state) } }
    }
    /// Called on every change, including pauses from a phone call.
    var onStateChange: ((State) -> Void)?
    private(set) var elapsed: TimeInterval = 0
    /// 0...1, for the level ring.
    private(set) var level: Double = 0

    private var recorder: AVAudioRecorder?
    private var meterTask: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?

    static func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start(writingTo url: URL) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        guard recorder.record() else {
            throw CocoaError(.fileWriteUnknown)
        }
        self.recorder = recorder
        elapsed = 0
        state = .recording
        observeInterruptions()
        startMetering()
    }

    func pause() {
        guard let recorder, state == .recording else { return }
        recorder.pause()
        state = .paused(byInterruption: false)
        level = 0
    }

    func resume() {
        guard let recorder, case .paused = state else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        if recorder.record() { state = .recording }
    }

    /// Finishes the file and returns its length in seconds.
    func stop() -> TimeInterval {
        guard let recorder else { return 0 }
        let duration = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        meterTask?.cancel()
        meterTask = nil
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        interruptionObserver = nil
        state = .idle
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return duration
    }

    private func startMetering() {
        meterTask?.cancel()
        meterTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let recorder = self.recorder else { return }
                if recorder.isRecording {
                    recorder.updateMeters()
                    let power = Double(recorder.averagePower(forChannel: 0)) // -160...0 dB
                    self.level = max(0, min(1, (power + 50) / 50))
                    self.elapsed = recorder.currentTime
                }
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    /// A phone call pauses the recording. It resumes only if iOS says it should;
    /// otherwise it stays paused and the person can resume or stop.
    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let info = note.userInfo ?? [:]
            let type = (info[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let options = AVAudioSession.InterruptionOptions(
                rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            )
            MainActor.assumeIsolated {
                self?.handleInterruption(type: type, options: options)
            }
        }
    }

    private func handleInterruption(type: AVAudioSession.InterruptionType?, options: AVAudioSession.InterruptionOptions) {
        switch type {
        case .began:
            guard state == .recording else { return }
            recorder?.pause()
            state = .paused(byInterruption: true)
            level = 0
        case .ended:
            guard state == .paused(byInterruption: true), options.contains(.shouldResume) else { return }
            resume()
        default:
            break
        }
    }
}
