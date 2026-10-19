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
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.opacity)
                    .animation(.easeInOut, value: headline)

                Text(controller.isActive ? recorder.elapsed.clockString : " ")
                    .font(.system(.title3, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)

                RecordButton(
                    isActive: controller.isActive,
                    isBreathing: recorder.state == .recording
                ) {
                    if controller.isActive {
                        controller.stop()
                    } else {
                        Task { await controller.start() }
                    }
                }

                ZStack {
                    Text("Say anything. Nothing here is judged.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .opacity(controller.isActive ? 0 : 1)
                    pauseButton
                        .opacity(controller.isActive ? 1 : 0)
                        .disabled(!controller.isActive)
                }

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
            .foregroundStyle(Theme.ink)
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
                .foregroundStyle(Theme.attention)
                .multilineTextAlignment(.center)
        } else {
            Label("Stays on this iPhone", systemImage: "lock")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

/// Peach button inside two soft rings. While recording, the rings breathe
/// slowly instead of jumping with the voice level, so the screen stays calm.
private struct RecordButton: View {
    let isActive: Bool
    let isBreathing: Bool
    let action: () -> Void

    @State private var inhale = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Theme.wash)
                    .frame(width: 228, height: 228)
                    .scaleEffect(isBreathing && inhale ? 1.0 : 0.9)
                Circle()
                    .fill(Theme.halo)
                    .frame(width: 184, height: 184)
                    .scaleEffect(isBreathing && inhale ? 1.0 : 0.94)
                Circle()
                    .fill(Theme.peach)
                    .frame(width: 136, height: 136)
                Image(systemName: isActive ? "stop.fill" : "mic.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(Theme.onPeach)
            }
            .frame(width: 236, height: 236)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActive ? "Stop and save recording" : "Start recording")
        .sensoryFeedback(.impact(weight: .light), trigger: isActive)
        .onChange(of: isBreathing, initial: true) { _, breathing in
            guard !reduceMotion else { return }
            if breathing {
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { inhale = true }
            } else {
                withAnimation(.easeInOut(duration: 0.6)) { inhale = false }
            }
        }
    }
}
