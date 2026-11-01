import Foundation
import SwiftData

public enum TrackerMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    public static var stages: [MigrationStage] { [migrateV1toV2] }

    /// Adds season episodes and per-show alerts. Existing shows are marked as never refreshed so
    /// their episodes load on the next launch.
    static var migrateV1toV2: MigrationStage {
        .custom(
            fromVersion: SchemaV1.self,
            toVersion: SchemaV2.self,
            willMigrate: nil,
            didMigrate: { context in
                for show in try context.fetch(FetchDescriptor<SchemaV2.TrackedShow>()) {
                    show.lastRefreshedAt = nil
                }
                try context.save()
            }
        )
    }
}

/// Builds the app's SwiftData container. Data stays on this device: CloudKit is explicitly off.
public enum TrackerStore {
    public static var currentSchema: Schema { Schema(versionedSchema: SchemaV2.self) }

    /// - Parameters:
    ///   - inMemory: Keeps the store in memory only, for previews and tests.
    ///   - url: A custom store location; `nil` uses the app's default location.
    public static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let configuration =
            if let url {
                ModelConfiguration(schema: currentSchema, url: url, cloudKitDatabase: .none)
            } else {
                ModelConfiguration(
                    "TvTracker",
                    schema: currentSchema,
                    isStoredInMemoryOnly: inMemory,
                    allowsSave: true,
                    groupContainer: .none,
                    cloudKitDatabase: .none
                )
            }
        return try ModelContainer(
            for: currentSchema,
            migrationPlan: TrackerMigrationPlan.self,
            configurations: configuration
        )
    }
}
