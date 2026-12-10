import Foundation
import Virtualization

/// Finds, creates, and deletes VM bundles in a library folder.
public struct VMLibrary: Sendable {
    public let root: URL

    /// `~/Library/Application Support/SiliconVirt/Machines` (inside the app container when sandboxed).
    public static var defaultRoot: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: "SiliconVirt/Machines", directoryHint: .isDirectory)
    }

    public init(root: URL = VMLibrary.defaultRoot) {
        self.root = root
    }

    /// All bundles, sorted by name.
    public func bundles() throws -> [VMBundle] {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let entries = try FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        return entries
            .filter { $0.pathExtension == VMBundle.pathExtension }
            .map(VMBundle.init(url:))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Creates a new bundle. The folder name is made unique if needed.
    public func create(_ configuration: VMConfiguration) throws -> VMBundle {
        let issues = configuration.structuralIssues()
        guard issues.isEmpty else { throw SiliconVirtError.invalidConfiguration(issues) }
        let target = uniqueURL(for: configuration.name)
        return try VMBundle.create(at: target, configuration: configuration)
    }

    /// Moves a bundle to the Trash.
    public func delete(_ bundle: VMBundle) throws {
        try FileManager.default.trashItem(at: bundle.url, resultingItemURL: nil)
    }

    /// Copies a machine's disks and platform identity into a new bundle with a new identity.
    /// Snapshots, logs, and restore images are not copied: saved states belong to the original machine.
    public func duplicate(_ bundle: VMBundle, named name: String) throws -> VMBundle {
        var configuration = try bundle.loadConfiguration()
        configuration.id = UUID()
        configuration.name = name
        configuration.createdAt = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))

        let target = uniqueURL(for: name)
        let copy = try VMBundle.create(at: target, configuration: configuration)
        let fm = FileManager.default
        for folder in [bundle.disksDirectory, bundle.platformDirectory] where fm.fileExists(atPath: folder.path) {
            let destination = copy.url.appending(path: folder.lastPathComponent, directoryHint: .isDirectory)
            try? fm.removeItem(at: destination)
            try fm.copyItem(at: folder, to: destination)
        }

        // A new machine identifier keeps two machines from sharing one identity.
        if fm.fileExists(atPath: copy.machineIdentifierURL.path) {
            switch configuration.guest {
            case .linux:
                try VZGenericMachineIdentifier().dataRepresentation.write(to: copy.machineIdentifierURL, options: .atomic)
            case .macOS:
                try VZMacMachineIdentifier().dataRepresentation.write(to: copy.machineIdentifierURL, options: .atomic)
            }
        }
        return copy
    }

    /// Renames the machine and its folder. The folder keeps its place in the library.
    /// Callers must make sure the machine is stopped.
    @discardableResult
    public func rename(_ bundle: VMBundle, to name: String) throws -> VMBundle {
        var configuration = try bundle.loadConfiguration()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SiliconVirtError.invalidConfiguration(["The machine needs a name."])
        }
        configuration.name = trimmed

        let destination: URL
        if Self.sanitize(trimmed) == bundle.name {
            destination = bundle.url
        } else {
            destination = uniqueURL(for: trimmed, excluding: bundle.url)
            try FileManager.default.moveItem(at: bundle.url, to: destination)
        }
        let renamed = VMBundle(url: destination)
        try renamed.saveConfiguration(configuration)
        return renamed
    }

    func uniqueURL(for name: String, excluding excluded: URL? = nil) -> URL {
        let base = Self.sanitize(name)
        var candidate = root.appending(path: "\(base).\(VMBundle.pathExtension)", directoryHint: .isDirectory)
        var index = 2
        while candidate != excluded && FileManager.default.fileExists(atPath: candidate.path) {
            candidate = root.appending(path: "\(base) \(index).\(VMBundle.pathExtension)", directoryHint: .isDirectory)
            index += 1
        }
        return candidate
    }

    static func sanitize(_ name: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\")
        let cleaned = name.components(separatedBy: forbidden).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Virtual Machine" : cleaned
    }
}
