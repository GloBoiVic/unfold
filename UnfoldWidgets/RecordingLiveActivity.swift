import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Shows that Unfold is recording, for how long, and whether it's paused.
struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            LockScreenView(state: context.state)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    StatusLabel(state: state, scheme: .dark)
                        .padding(.leading, 6)
                        .padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedText(state: state)
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Tide.ink(.dark))
                        .frame(maxWidth: 110, alignment: .trailing)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Label("Stays on this iPhone", systemImage: "lock")
                            .font(.footnote)
                            .foregroundStyle(Tide.secondaryText(.dark))
                        Spacer()
                        StopButton(compact: false)
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: state.isPaused ? "pause.fill" : "mic.fill")
                    .foregroundStyle(state.isPaused ? Tide.secondaryText(.dark) : Tide.peach)
            } compactTrailing: {
                ElapsedText(state: state)
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .foregroundStyle(state.isPaused ? Tide.secondaryText(.dark) : Tide.peach)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: state.isPaused ? "pause.fill" : "mic.fill")
                    .foregroundStyle(state.isPaused ? Tide.secondaryText(.dark) : Tide.peach)
            }
            .keylineTint(Tide.peach)
        }
    }
}

private struct LockScreenView: View {
    let state: RecordingActivityAttributes.ContentState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                StatusLabel(state: state, scheme: scheme)
                ElapsedText(state: state, alignment: .leading)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(Tide.ink(scheme))
            }
            Spacer(minLength: 0)
            StopButton(compact: true)
        }
        .padding(16)
        .activityBackgroundTint(Tide.background(scheme))
        .activitySystemActionForegroundColor(Tide.ink(scheme))
    }
}

/// A peach dot and "Recording", or a muted "Paused".
private struct StatusLabel: View {
    let state: RecordingActivityAttributes.ContentState
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(state.isPaused ? Tide.secondaryText(scheme) : Tide.peach)
                .frame(width: 8, height: 8)
            Text(state.isPaused ? "Paused" : "Recording")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(Tide.ink(scheme))
            Text("Unfold")
                .font(.subheadline)
                .foregroundStyle(Tide.secondaryText(scheme))
        }
    }
}

/// A system timer, so it ticks on its own without the app sending updates.
/// It always takes the full width it is offered, hence the explicit alignment.
private struct ElapsedText: View {
    let state: RecordingActivityAttributes.ContentState
    var alignment: TextAlignment = .trailing

    var body: some View {
        Text(
            timerInterval: state.timerStart...Date.distantFuture,
            pauseTime: state.pausedAt,
            countsDown: false
        )
        .monospacedDigit()
        .multilineTextAlignment(alignment)
    }
}

private struct StopButton: View {
    /// A round icon button on the lock screen; a labeled capsule in the island.
    let compact: Bool

    var body: some View {
        Button(intent: StopRecordingIntent()) {
            if compact {
                Image(systemName: "stop.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 52, height: 52)
                    .background(Tide.peach, in: Circle())
            } else {
                Label("Stop", systemImage: "stop.fill")
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Tide.peach, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Tide.onPeach)
        .accessibilityLabel("Stop and save recording")
    }
}

/// The Tide palette from the app's Theme. Chosen per color scheme here rather
/// than with dynamic colors, which widgets resolve unreliably. The Dynamic
/// Island is always dark, so it passes `.dark`.
private enum Tide {
    static let peach = Color(hex: 0xF4A48C)
    static let onPeach = Color(hex: 0x15303A)

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x0E1E24) : Color(hex: 0xEEF4F3)
    }

    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xE6F0EE) : Color(hex: 0x15303A)
    }

    static func secondaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x9DB4B9) : Color(hex: 0x4F6A73)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

#Preview("Lock screen", as: .content, using: RecordingActivityAttributes()) {
    RecordingLiveActivity()
} contentStates: {
    RecordingActivityAttributes.ContentState(timerStart: .now - 42, pausedAt: nil)
    RecordingActivityAttributes.ContentState(timerStart: .now - 125, pausedAt: .now)
}
