import SwiftUI

/// An empty app that only hosts the UnfoldKit research tests on a physical
/// iPhone, where Xcode can't run package tests without a host app.
/// It isn't Unfold: it has its own identifier and sandbox, and can't see
/// Unfold's journal. See docs/research/iphone-validation.md.
@main
struct ValidationHostApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Unfold validation host\nRuns research tests with fictional data.")
                .multilineTextAlignment(.center)
                .padding()
        }
    }
}
