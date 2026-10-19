import Foundation
import SwiftData

public enum Persistence {
    /// The on-device database. CloudKit sync is explicitly off.
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: Entry.self, configurations: configuration)
    }
}
