import SwiftUI
import UnfoldKit

struct RootView: View {
    @Environment(AppLock.self) private var lock
    @State private var tab: Tab = .record

    enum Tab { case record, journal, explore }

    var body: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Record", systemImage: "mic", value: Tab.record) {
                RecordView()
            }
            SwiftUI.Tab("Journal", systemImage: "book.closed", value: Tab.journal) {
                JournalView()
            }
            // iOS's search tab: the round search button at the end of the tab bar.
            SwiftUI.Tab("Explore", systemImage: "magnifyingglass", value: Tab.explore, role: .search) {
                ExploreView()
            }
        }
        .tint(Theme.accent)
        .task { lock.offerIfNeeded() }
        .sheet(isPresented: Bindable(lock).isOfferShowing) {
            FaceIDOfferView()
        }
    }
}
