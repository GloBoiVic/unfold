import SwiftUI
import UnfoldKit

struct RootView: View {
    @Environment(AppLock.self) private var lock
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
        .task { lock.offerIfNeeded() }
        .sheet(isPresented: Bindable(lock).isOfferShowing) {
            FaceIDOfferView()
        }
    }
}
