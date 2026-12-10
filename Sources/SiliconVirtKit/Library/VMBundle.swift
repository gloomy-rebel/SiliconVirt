import Foundation

/// A virtual machine stored as a folder (`<name>.svvm`) that can be moved, copied, or backed up.
///
/// Layout:
/// ```
/// <name>.svvm/
///   vm.json                 configuration (VMConfiguration)
///   platform/               machine identifier, hardware model, EFI/aux storage
///   disks/                  raw disk images created by the app
///   snapshots/              saved machine states (.vzstate) with metadata
///   logs/                   serial logs
///   restore/                downloaded macOS restore images
/// ```
public struct VMBundle: Identifiable, Hashable, Sendable {
    public static let pathExtension = "svvm"

    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public var id: URL { url }
    public var name: String { url.deletingPathExtension().lastPathComponent }

    public var configURL: URL { url.appending(path: "vm.json") }
    public var platformDirectory: URL { url.appending(path: "platform", directoryHint: .isDirectory) }
    public var disksDirectory: URL { url.appending(path: "disks", directoryHint: .isDirectory) }
    public var snapshotsDirectory: URL { url.appending(path: "snapshots", directoryHint: .isDirectory) }
    public var logsDirectory: URL { url.appending(path: "logs", directoryHint: .isDirectory) }
    public var restoreDirectory: URL { url.appending(path: "restore", directoryHint: .isDirectory) }

    public var machineIdentifierURL: URL { platformDirectory.appending(path: "machine-identifier.bin") }
    public var hardwareModelURL: URL { platformDirectory.appending(path: "hardware-model.bin") }
    public var auxiliaryStorageURL: URL { platformDirectory.appending(path: "auxiliary-storage.bin") }
    public var efiVariableStoreURL: URL { platformDirectory.appending(path: "efi-variables.bin") }

    public func serialLogURL(for port: SerialPort) -> URL {
        logsDirectory.appending(path: "serial-\(port.id.uuidString).log")
    }

    public func diskURL(relativePath: String) -> URL {
        disksDirectory.appending(path: relativePath)
    }

    public func loadConfiguration() throws -> VMConfiguration {
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw SiliconVirtError.bundleNotFound(url)
        }
        let data = try Data(contentsOf: configURL)
        return try Self.decoder.decode(VMConfiguration.self, from: data)
    }

    public func saveConfiguration(_ configuration: VMConfiguration) throws {
        let data = try Self.encoder.encode(configuration)
        try data.write(to: configURL, options: .atomic)
    }

    /// Creates the bundle folder tree and writes the initial configuration.
    public static func create(at url: URL, configuration: VMConfiguration) throws -> VMBundle {
        let bundle = VMBundle(url: url)
        let fm = FileManager.default
        for folder in [url, bundle.platformDirectory, bundle.disksDirectory,
                       bundle.snapshotsDirectory, bundle.logsDirectory, bundle.restoreDirectory] {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try bundle.saveConfiguration(configuration)
        return bundle
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()
}
