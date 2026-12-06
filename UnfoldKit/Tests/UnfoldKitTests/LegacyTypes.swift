import Foundation
@testable import UnfoldKit

// Frozen copies of the classification types Unfold stored before they were
// retired (issue #43), so the older-store fixtures in the tests can still be written.

enum LegacyAnalysisStatus: String {
    case pending, analyzing, analyzed, failed, waitingForModel
}

enum LegacyPassageKind: String, Codable, Hashable {
    case observation, intention, commitment, reportedAction
}

struct LegacyPassage: Codable, Hashable {
    var id = UUID()
    var kind: LegacyPassageKind
    var quote: String
    var range: QuoteRange
}

struct LegacyEntryTheme: Codable, Hashable {
    var name: String
    var quote: String
    var range: QuoteRange
}
