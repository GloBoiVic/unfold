import SwiftUI

struct RootView: View {
    @State private var tab: Tab = .record

    enum Tab { case record, journal }

    var body: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Record", systemImage: "mic", value: Tab.record) {
                RecordView()
            }
            SwiftUI.Tab("Journal", systemImage: "book.closed", value: Tab.journal) {
                JournalView()
            }
        }
        .tint(Theme.accent)
    }
}
