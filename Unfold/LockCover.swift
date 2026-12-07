import SwiftUI
import UIKit
import UnfoldKit

/// Puts the lock screen in its own window above everything the app shows,
/// including sheets and confirmation dialogs, which a plain overlay can't cover.
/// The screens underneath stay alive, so a recording carries on while locked.
@MainActor
final class LockCover {
    private var window: UIWindow?

    func update(covered: Bool, lock: AppLock, recording: RecordingController) {
        if covered {
            show(lock: lock, recording: recording)
        } else {
            window?.isHidden = true
        }
    }

    private func show(lock: AppLock, recording: RecordingController) {
        // The keyboard has its own window above this one: close it, so the
        // search field's text and suggestions don't show over the lock.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if window == nil {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let host = UIHostingController(
                rootView: LockScreenView()
                    .environment(lock)
                    .environment(recording)
            )
            host.view.accessibilityViewIsModal = true
            let window = UIWindow(windowScene: scene)
            window.rootViewController = host
            window.windowLevel = .alert + 1
            window.overrideUserInterfaceStyle = AppearanceMode(
                stored: UserDefaults.standard.string(forKey: AppearanceMode.storageKey) ?? ""
            ).interfaceStyle
            self.window = window
        }
        window?.isHidden = false
    }
}
