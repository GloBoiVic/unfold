import SwiftUI
import UnfoldKit

/// Covers the journal while it is locked. Nothing from the journal appears here.
struct LockScreenView: View {
    @Environment(AppLock.self) private var lock
    @Environment(RecordingController.self) private var recording

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "lock")
                    .font(.system(size: 36, weight: .regular))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 96, height: 96)
                    .background(Theme.halo, in: Circle())
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("Your journal is locked.")
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("Only you can open it.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }

                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label("Unlock", systemImage: "faceid")
                }
                .buttonStyle(CalmPrimaryButtonStyle())
                .disabled(lock.isAuthenticating)

                // Always takes up room, so the layout doesn't jump.
                Text(lock.message ?? " ")
                    .font(.footnote)
                    .foregroundStyle(Theme.attention)
                    .multilineTextAlignment(.center)

                Spacer()

                Text(recording.isActive ? "Your recording is safe." : " ")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .frame(minHeight: 60)
            }
            .padding(.horizontal, 24)
        }
    }
}

/// Offered once, the first time Unfold opens. Face ID stays off unless accepted.
struct FaceIDOfferView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "faceid")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 84, height: 84)
                    .background(Theme.halo, in: Circle())
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("Keep your journal private?")
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("Unfold can ask for Face ID before it opens. Your iPhone passcode works too.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 8) {
                    Button("Use Face ID") {
                        Task { await lock.acceptOffer() }
                    }
                    .buttonStyle(CalmPrimaryButtonStyle())
                    .disabled(lock.isAuthenticating)

                    Button("Not now") { lock.declineOffer() }
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.vertical, 8)
                }

                Text("You can change this any time with the shield on the Journal tab.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
        }
        .presentationDetents([.medium])
    }
}

/// The one warm button on a screen, in the same peach as the record button.
struct CalmPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(Theme.onPeach)
            .padding(.horizontal, 32)
            .padding(.vertical, 14)
            .background(Theme.peach, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
