import Foundation

/// A saved machine state. The `.vzstate` file holds the memory and device state; the JSON file holds metadata.
public struct Snapshot: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var sizeBytes: UInt64

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date(), sizeBytes: UInt64 = 0) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.sizeBytes = sizeBytes
    }
}

public enum SnapshotStore {
    public static func list(in bundle: VMBundle) -> [Snapshot] {
        let entries = (try? FileManager.default.contentsOfDirectory(at: bundle.snapshotsDirectory, includingPropertiesForKeys: nil)) ?? []
        return entries
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> Snapshot? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? VMBundle.decoder.decode(Snapshot.self, from: data)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public static func stateURL(for snapshot: Snapshot, in bundle: VMBundle) -> URL {
        bundle.snapshotsDirectory.appending(path: "\(snapshot.id.uuidString).vzstate")
    }

    static func metadataURL(for snapshot: Snapshot, in bundle: VMBundle) -> URL {
        bundle.snapshotsDirectory.appending(path: "\(snapshot.id.uuidString).json")
    }

    /// Records metadata after the state file has been written.
    public static func record(_ snapshot: Snapshot, in bundle: VMBundle) throws -> Snapshot {
        var updated = snapshot
        let state = stateURL(for: snapshot, in: bundle)
        updated.sizeBytes = DiskImage.logicalSize(of: state) ?? 0
        let data = try VMBundle.encoder.encode(updated)
        try data.write(to: metadataURL(for: snapshot, in: bundle), options: .atomic)
        return updated
    }

    public static func delete(_ snapshot: Snapshot, in bundle: VMBundle) throws {
        let fm = FileManager.default
        for url in [stateURL(for: snapshot, in: bundle), metadataURL(for: snapshot, in: bundle)] where fm.fileExists(atPath: url.path) {
            try fm.removeItem(at: url)
        }
    }
}
