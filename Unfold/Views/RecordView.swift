import SwiftUI
import UnfoldKit

/// A quiet space with one button. No prompts.
struct RecordView: View {
    @Environment(RecordingController.self) private var controller
    @Environment(\.openURL) private var openURL

    private var recorder: AudioRecorder { controller.recorder }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                Text(headline)
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(.primary)
                    .contentTransition(.opacity)
                    .animation(.easeInOut, value: headline)

                Text(controller.isActive ? recorder.elapsed.clockString : " ")
                    .font(.system(.title3, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)

                RecordButton(
                    isActive: controller.isActive,
                    isPaused: recorder.state != .recording,
                    level: recorder.level
                ) {
                    if controller.isActive {
                        controller.stop()
                    } else {
                        Task { await controller.start() }
                    }
                }

                pauseButton
                    .opacity(controller.isActive ? 1 : 0)
                    .disabled(!controller.isActive)

                Spacer()

                footer
                    .frame(minHeight: 60)
            }
            .padding(.horizontal, 24)
        }
    }

    private var headline: String {
        switch recorder.state {
        case .idle: controller.justSaved ? "Saved." : "Whenever you're ready."
        case .recording: "Listening."
        case .paused(byInterruption: true): "Paused by a call or alert."
        case .paused: "Paused."
        }
    }

    private var pauseButton: some View {
        Button {
            controller.togglePause()
        } label: {
            Label(
                recorder.state == .recording ? "Pause" : "Resume",
                systemImage: recorder.state == .recording ? "pause.fill" : "play.fill"
            )
            .font(.callout.weight(.medium))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Theme.surface, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var footer: some View {
        if controller.micDenied {
            VStack(spacing: 8) {
                Text("Unfold needs microphone access to record.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.footnote.weight(.semibold))
            }
        } else if let message = controller.errorMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(Theme.recording)
                .multilineTextAlignment(.center)
        } else {
            Label("Recorded and transcribed on this iPhone", systemImage: "lock")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

private struct RecordButton: View {
    let isActive: Bool
    let isPaused: Bool
    let level: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Theme.recording.opacity(isActive && !isPaused ? 0.18 : 0))
                    .frame(width: 210, height: 210)
                    .scaleEffect(0.75 + 0.25 * level)
                    .animation(.easeOut(duration: 0.12), value: level)

                Circle()
                    .fill(isActive ? Theme.recording : Theme.accent)
                    .frame(width: 132, height: 132)
                    .shadow(color: .black.opacity(0.12), radius: 16, y: 8)

                Image(systemName: isActive ? "stop.fill" : "mic.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(width: 220, height: 220)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActive ? "Stop and save recording" : "Start recording")
        .sensoryFeedback(.impact(weight: .medium), trigger: isActive)
    }
}
