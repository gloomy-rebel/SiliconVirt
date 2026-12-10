import Foundation
import Testing
@testable import SiliconVirtKit

@Suite("VM library and disks")
struct LibraryTests {

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "svtests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static let disk = StorageDevice(label: "Disk", interface: .virtioBlock,
                                     backing: .diskImage(relativePath: "disk0.img", readOnly: false, caching: .automatic, sync: .full))

    @Test("Creating a machine writes a bundle that the library can list")
    func createAndList() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = VMLibrary(root: root)

        var config = VMConfiguration.makeDefault(name: "Alpine", guest: .linux)
        config.storage = [Self.disk]
        let bundle = try library.create(config)

        #expect(bundle.url.pathExtension == "svvm")
        #expect(FileManager.default.fileExists(atPath: bundle.configURL.path))
        #expect(FileManager.default.fileExists(atPath: bundle.disksDirectory.path))

        let listed = try library.bundles()
        #expect(listed.count == 1)
        #expect(try listed[0].loadConfiguration().name == "Alpine")
    }

    @Test("Duplicate names get a numbered folder")
    func uniqueNames() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = VMLibrary(root: root)
        var config = VMConfiguration.makeDefault(name: "Box", guest: .linux)
        config.storage = [Self.disk]
        let first = try library.create(config)
        let second = try library.create(config)
        #expect(first.url.lastPathComponent == "Box.svvm")
        #expect(second.url.lastPathComponent == "Box 2.svvm")
    }

    @Test("Invalid configurations are refused before anything is written")
    func refusesInvalid() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = VMLibrary(root: root)
        let config = VMConfiguration.makeDefault(name: "", guest: .linux)
        #expect(throws: SiliconVirtError.self) { try library.create(config) }
        #expect(try library.bundles().isEmpty)
    }

    @Test("Sparse disk images report their full logical size")
    func sparseDisk() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "disk.img")
        try DiskImage.createSparseRaw(at: url, gibibytes: 2)
        #expect(DiskImage.logicalSize(of: url) == 2 * 1024 * 1024 * 1024)
    }

    @Test("Zero-sized disks are rejected")
    func zeroDisk() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: SiliconVirtError.self) {
            try DiskImage.createSparseRaw(at: root.appending(path: "x.img"), gibibytes: 0)
        }
    }

    @Test("Snapshot metadata is recorded and listed newest first")
    func snapshots() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let bundle = try VMBundle.create(at: root.appending(path: "S.svvm"),
                                         configuration: VMConfiguration.makeDefault(name: "S", guest: .linux))

        let older = Snapshot(name: "old", createdAt: Date(timeIntervalSince1970: 1_000))
        let newer = Snapshot(name: "new", createdAt: Date(timeIntervalSince1970: 2_000))
        for snapshot in [older, newer] {
            try Data("state".utf8).write(to: SnapshotStore.stateURL(for: snapshot, in: bundle))
            _ = try SnapshotStore.record(snapshot, in: bundle)
        }

        let listed = SnapshotStore.list(in: bundle)
        #expect(listed.map(\.name) == ["new", "old"])
        #expect(listed.first?.sizeBytes == 5)

        try SnapshotStore.delete(newer, in: bundle)
        #expect(SnapshotStore.list(in: bundle).map(\.name) == ["old"])
    }
}
