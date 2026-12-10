import Foundation
import Virtualization

/// Creates the platform identity files a machine needs before its first boot.
public enum MachineProvisioner {

    /// Linux: a generic machine identifier and, for UEFI boot, an empty variable store.
    /// Existing identity files are kept, so running this again never changes the machine's identity.
    public static func provisionLinux(configuration: VMConfiguration, bundle: VMBundle) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: bundle.platformDirectory, withIntermediateDirectories: true)
        if !fm.fileExists(atPath: bundle.machineIdentifierURL.path) {
            try VZGenericMachineIdentifier().dataRepresentation.write(to: bundle.machineIdentifierURL, options: .atomic)
        }
        if case .efi = configuration.boot, !fm.fileExists(atPath: bundle.efiVariableStoreURL.path) {
            _ = try VZEFIVariableStore(creatingVariableStoreAt: bundle.efiVariableStoreURL, options: [])
        }
    }

    /// macOS: hardware model, machine identifier, and auxiliary storage taken from a restore image.
    /// Returns the minimum resources the image supports so the UI can clamp the sliders.
    @discardableResult
    public static func provisionMacOS(restoreImage: VZMacOSRestoreImage, bundle: VMBundle) throws -> MacRequirements {
        guard let requirements = restoreImage.mostFeaturefulSupportedConfiguration, requirements.hardwareModel.isSupported else {
            throw SiliconVirtError.unsupported("This Mac cannot run \(restoreImage.buildVersion).")
        }
        let fm = FileManager.default
        try fm.createDirectory(at: bundle.platformDirectory, withIntermediateDirectories: true)

        let model = requirements.hardwareModel
        try model.dataRepresentation.write(to: bundle.hardwareModelURL, options: .atomic)
        let identifier = VZMacMachineIdentifier()
        try identifier.dataRepresentation.write(to: bundle.machineIdentifierURL, options: .atomic)
        if fm.fileExists(atPath: bundle.auxiliaryStorageURL.path) {
            try fm.removeItem(at: bundle.auxiliaryStorageURL)
        }
        _ = try VZMacAuxiliaryStorage(creatingStorageAt: bundle.auxiliaryStorageURL, hardwareModel: model, options: [])

        return MacRequirements(
            minimumCPUCount: requirements.minimumSupportedCPUCount,
            minimumMemoryMiB: requirements.minimumSupportedMemorySize / (1024 * 1024),
            buildVersion: restoreImage.buildVersion
        )
    }

    public struct MacRequirements: Equatable, Sendable {
        public let minimumCPUCount: Int
        public let minimumMemoryMiB: UInt64
        public let buildVersion: String
    }
}
