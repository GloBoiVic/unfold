import SwiftUI
import WidgetKit

/// Only the recording Live Activity; Unfold has no home screen widgets.
@main
struct UnfoldWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RecordingLiveActivity()
    }
}
