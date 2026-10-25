import Testing
@testable import UnfoldKit

@Suite struct AppearanceModeTests {
    @Test func savedChoiceComesBackAsTheSameChoice() {
        for mode in AppearanceMode.allCases {
            #expect(AppearanceMode(stored: mode.rawValue) == mode)
        }
    }

    @Test func missingOrUnknownSavedValueFollowsTheIPhone() {
        #expect(AppearanceMode(stored: "") == .system)
        #expect(AppearanceMode(stored: "sepia") == .system)
    }
}
