import SwiftUI
import UIKit
import UnfoldKit

extension AppearanceMode {
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// Sets the look on every window, so sheets, dialogs and the Face ID cover
    /// follow it too. A SwiftUI-only setting would miss the cover's own window.
    func apply() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = interfaceStyle
            }
        }
    }
}
