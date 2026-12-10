import Foundation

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

    func uniqueURL(for name: String) -> URL {
        let base = Self.sanitize(name)
        var candidate = root.appending(path: "\(base).\(VMBundle.pathExtension)", directoryHint: .isDirectory)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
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
