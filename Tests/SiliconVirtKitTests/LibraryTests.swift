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

@Suite("Duplicate and rename")
struct DuplicateRenameTests {

    static func makeLibraryWithMachine() throws -> (VMLibrary, VMBundle, URL) {
        let root = try LibraryTests.temporaryDirectory()
        let library = VMLibrary(root: root)
        var config = VMConfiguration.makeDefault(name: "Source", guest: .linux)
        config.storage = [LibraryTests.disk]
        let bundle = try library.create(config)
        try DiskImage.createSparseRaw(at: bundle.diskURL(relativePath: "disk0.img"), gibibytes: 1)
        try MachineProvisioner.provisionLinux(configuration: config, bundle: bundle)
        try Data("snapshot".utf8).write(to: bundle.snapshotsDirectory.appending(path: "old.vzstate"))
        return (library, bundle, root)
    }

    @Test("Duplicate gets a new identity, copies disks, and skips snapshots")
    func duplicate() throws {
        let (library, source, root) = try Self.makeLibraryWithMachine()
        defer { try? FileManager.default.removeItem(at: root) }

        let copy = try library.duplicate(source, named: "Source Copy")

        #expect(copy.url != source.url)
        #expect(copy.name == "Source Copy")
        let original = try source.loadConfiguration()
        let duplicated = try copy.loadConfiguration()
        #expect(duplicated.id != original.id)
        #expect(duplicated.name == "Source Copy")
        #expect(FileManager.default.fileExists(atPath: copy.diskURL(relativePath: "disk0.img").path))
        #expect(try Data(contentsOf: copy.machineIdentifierURL) != Data(contentsOf: source.machineIdentifierURL))
        #expect(try FileManager.default.contentsOfDirectory(atPath: copy.snapshotsDirectory.path).isEmpty)
        #expect(try library.bundles().count == 2)
    }

    @Test("Rename changes the name and moves the folder")
    func rename() throws {
        let (library, source, root) = try Self.makeLibraryWithMachine()
        defer { try? FileManager.default.removeItem(at: root) }

        let renamed = try library.rename(source, to: "Renamed")

        #expect(renamed.name == "Renamed")
        #expect(!FileManager.default.fileExists(atPath: source.url.path))
        #expect(try renamed.loadConfiguration().name == "Renamed")
        #expect(try library.bundles().map(\.name) == ["Renamed"])
    }

    @Test("Renaming to a name already in use gets a numbered folder")
    func renameCollision() throws {
        let (library, source, root) = try Self.makeLibraryWithMachine()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try library.duplicate(source, named: "Other")

        let renamed = try library.rename(source, to: "Other")

        #expect(renamed.url.lastPathComponent == "Other 2.svvm")
        #expect(try renamed.loadConfiguration().name == "Other")
    }

    @Test("Renaming to the same folder name keeps the folder")
    func renameSameFolder() throws {
        let (library, source, root) = try Self.makeLibraryWithMachine()
        defer { try? FileManager.default.removeItem(at: root) }

        let renamed = try library.rename(source, to: "Source")

        #expect(renamed.url == source.url)
    }

    @Test("Empty names are refused")
    func emptyName() throws {
        let (library, source, root) = try Self.makeLibraryWithMachine()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: SiliconVirtError.self) { try library.rename(source, to: "  ") }
    }
}
