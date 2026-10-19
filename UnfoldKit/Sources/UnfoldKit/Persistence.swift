import Foundation
import SwiftData

public enum Persistence {
    /// The on-device database. CloudKit sync is explicitly off.
    /// `url` stores the database somewhere other than the default (tests).
    public static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let configuration = if let url {
            ModelConfiguration(url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: Entry.self, configurations: configuration)
    }
}
