import Foundation

/// The guest families SiliconVirt can create.
public enum GuestOperatingSystem: String, Codable, CaseIterable, Identifiable, Sendable {
    case linux
    case macOS

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .linux: "Linux"
        case .macOS: "macOS"
        }
    }
}

/// A file chosen by the user. The bookmark lets a sandboxed app reopen it later.
public struct FileReference: Codable, Equatable, Hashable, Sendable {
    public var path: String
    public var bookmark: Data?

    public init(path: String, bookmark: Data? = nil) {
        self.path = path
        self.bookmark = bookmark
    }

    public var url: URL { URL(fileURLWithPath: path) }
    public var displayName: String { url.lastPathComponent }
}

// MARK: - Boot

public enum BootConfiguration: Codable, Equatable, Sendable {
    /// UEFI firmware with a persistent variable store (`VZEFIBootLoader`). Linux guests.
    case efi
    /// Direct kernel boot (`VZLinuxBootLoader`). Linux guests.
    case linuxKernel(kernel: FileReference, initramfs: FileReference?, commandLine: String)
    /// macOS guest boot loader (`VZMacOSBootLoader`).
    case macOS

    public var requiredGuest: GuestOperatingSystem {
        switch self {
        case .efi, .linuxKernel: .linux
        case .macOS: .macOS
        }
    }

    public var displayName: String {
        switch self {
        case .efi: "UEFI (EFI)"
        case .linuxKernel: "Linux kernel"
        case .macOS: "macOS"
        }
    }
}

// MARK: - Storage

public enum StorageInterface: String, Codable, CaseIterable, Identifiable, Sendable {
    case virtioBlock
    case nvme
    case usbMassStorage

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .virtioBlock: "VirtIO block"
        case .nvme: "NVMe"
        case .usbMassStorage: "USB mass storage"
        }
    }
}

public enum DiskCachingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case automatic, uncached, cached
    public var id: String { rawValue }
}

public enum DiskSynchronizationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case full, fsync, none
    public var id: String { rawValue }
}

public enum StorageBacking: Codable, Equatable, Sendable {
    /// A raw disk image stored inside the VM bundle (`disks/<relativePath>`).
    case diskImage(relativePath: String, readOnly: Bool, caching: DiskCachingMode, sync: DiskSynchronizationMode)
    /// An image outside the bundle, such as an installer ISO or an existing disk.
    case externalImage(FileReference, readOnly: Bool, caching: DiskCachingMode, sync: DiskSynchronizationMode)
    /// A block device or file opened through a file handle.
    case blockDevice(FileReference, readOnly: Bool, sync: DiskSynchronizationMode)
    /// A disk served over the network (`VZNetworkBlockDeviceStorageDeviceAttachment`).
    case networkBlock(url: URL, timeoutSeconds: Double, readOnly: Bool, sync: DiskSynchronizationMode)

    public var isReadOnly: Bool {
        switch self {
        case .diskImage(_, let ro, _, _), .externalImage(_, let ro, _, _),
             .blockDevice(_, let ro, _), .networkBlock(_, _, let ro, _):
            ro
        }
    }
}

public struct StorageDevice: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var interface: StorageInterface
    public var backing: StorageBacking

    public init(id: UUID = UUID(), label: String, interface: StorageInterface, backing: StorageBacking) {
        self.id = id
        self.label = label
        self.interface = interface
        self.backing = backing
    }
}

// MARK: - Network

public enum NetworkAttachment: Codable, Equatable, Sendable {
    /// Shared NAT through the host (`VZNATNetworkDeviceAttachment`).
    case nat
    /// Bridged to a host interface (`VZBridgedNetworkDeviceAttachment`). Needs the Apple-granted networking entitlement.
    case bridged(interfaceIdentifier: String)
    /// Datagram Unix socket to an external switch (`VZFileHandleNetworkDeviceAttachment`).
    case unixDatagram(peerSocketPath: String, maximumTransmissionUnit: Int)
    /// vmnet shared mode with host NAT (`VZVmnetNetworkDeviceAttachment`).
    case vmnetShared
    /// vmnet host-only mode (`VZVmnetNetworkDeviceAttachment`).
    case vmnetHost

    public var displayName: String {
        switch self {
        case .nat: "NAT"
        case .bridged: "Bridged"
        case .unixDatagram: "Unix datagram socket"
        case .vmnetShared: "vmnet shared"
        case .vmnetHost: "vmnet host-only"
        }
    }
}

public struct NetworkDevice: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var attachment: NetworkAttachment
    /// Locally administered MAC address (`aa:bb:cc:dd:ee:ff`). `nil` lets the framework choose.
    public var macAddress: String?

    public init(id: UUID = UUID(), label: String, attachment: NetworkAttachment, macAddress: String? = nil) {
        self.id = id
        self.label = label
        self.attachment = attachment
        self.macAddress = macAddress
    }
}

// MARK: - Shared folders

public enum SharedFolderMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// One folder exposed under the device tag (`VZSingleDirectoryShare`).
    case single
    /// Several named folders under one tag (`VZMultipleDirectoryShare`).
    case multiple
    /// Rosetta 2 translation for Linux guests (`VZLinuxRosettaDirectoryShare`).
    case rosetta

    public var id: String { rawValue }
}

public struct SharedFolder: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var reference: FileReference
    public var readOnly: Bool

    public init(id: UUID = UUID(), name: String, reference: FileReference, readOnly: Bool = false) {
        self.id = id
        self.name = name
        self.reference = reference
        self.readOnly = readOnly
    }
}

public struct SharedFolderDevice: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var tag: String
    public var mode: SharedFolderMode
    public var folders: [SharedFolder]

    public init(id: UUID = UUID(), tag: String, mode: SharedFolderMode, folders: [SharedFolder] = []) {
        self.id = id
        self.tag = tag
        self.mode = mode
        self.folders = folders
    }
}

// MARK: - Graphics, audio, input

public struct DisplaySize: Codable, Equatable, Hashable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

public struct MacDisplay: Codable, Equatable, Hashable, Sendable {
    public var width: Int
    public var height: Int
    public var pixelsPerInch: Int

    public init(width: Int, height: Int, pixelsPerInch: Int) {
        self.width = width
        self.height = height
        self.pixelsPerInch = pixelsPerInch
    }
}

public enum GraphicsConfiguration: Codable, Equatable, Sendable {
    case none
    /// VirtIO GPU with one or more scanouts (`VZVirtioGraphicsDeviceConfiguration`).
    case virtio(scanouts: [DisplaySize])
    /// Apple graphics for macOS guests (`VZMacGraphicsDeviceConfiguration`).
    case macDisplays([MacDisplay])
}

public struct AudioConfiguration: Codable, Equatable, Sendable {
    /// Plays guest audio through the host's default output.
    public var outputEnabled: Bool
    /// Routes the host's default microphone to the guest.
    public var inputEnabled: Bool

    public init(outputEnabled: Bool = true, inputEnabled: Bool = false) {
        self.outputEnabled = outputEnabled
        self.inputEnabled = inputEnabled
    }
}

public enum KeyboardKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case mac
    case usb
    public var id: String { rawValue }
}

public enum PointingKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case macTrackpad
    case usbScreenCoordinate
    public var id: String { rawValue }
}

// MARK: - Serial

public enum SerialAttachment: Codable, Equatable, Sendable {
    case none
    /// Writes guest output to `logs/<port id>.log` inside the bundle.
    case logFile
    /// Streams guest output to the app's live serial console.
    case hostPipe
}

public struct SerialPort: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var attachment: SerialAttachment

    public init(id: UUID = UUID(), name: String, attachment: SerialAttachment = .hostPipe) {
        self.id = id
        self.name = name
        self.attachment = attachment
    }
}

// MARK: - Machine

/// Everything needed to build a `VZVirtualMachineConfiguration`. Stored as `vm.json` in the bundle.
public struct VMConfiguration: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var notes: String
    public var createdAt: Date
    public var guest: GuestOperatingSystem
    public var boot: BootConfiguration
    public var cpuCount: Int
    public var memoryMiB: UInt64
    public var storage: [StorageDevice]
    public var network: [NetworkDevice]
    public var sharedFolders: [SharedFolderDevice]
    public var graphics: GraphicsConfiguration
    public var audio: AudioConfiguration
    public var keyboard: KeyboardKind
    public var pointingDevice: PointingKind
    public var serialPorts: [SerialPort]
    public var usbControllerEnabled: Bool
    public var clipboardSharing: Bool
    public var vsockEnabled: Bool
    public var entropyEnabled: Bool
    public var memoryBalloonEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        createdAt: Date = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970)),
        guest: GuestOperatingSystem,
        boot: BootConfiguration,
        cpuCount: Int = 2,
        memoryMiB: UInt64 = 4096,
        storage: [StorageDevice] = [],
        network: [NetworkDevice] = [],
        sharedFolders: [SharedFolderDevice] = [],
        graphics: GraphicsConfiguration,
        audio: AudioConfiguration = AudioConfiguration(),
        keyboard: KeyboardKind,
        pointingDevice: PointingKind,
        serialPorts: [SerialPort] = [],
        usbControllerEnabled: Bool = false,
        clipboardSharing: Bool = false,
        vsockEnabled: Bool = true,
        entropyEnabled: Bool = true,
        memoryBalloonEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.createdAt = createdAt
        self.guest = guest
        self.boot = boot
        self.cpuCount = cpuCount
        self.memoryMiB = memoryMiB
        self.storage = storage
        self.network = network
        self.sharedFolders = sharedFolders
        self.graphics = graphics
        self.audio = audio
        self.keyboard = keyboard
        self.pointingDevice = pointingDevice
        self.serialPorts = serialPorts
        self.usbControllerEnabled = usbControllerEnabled
        self.clipboardSharing = clipboardSharing
        self.vsockEnabled = vsockEnabled
        self.entropyEnabled = entropyEnabled
        self.memoryBalloonEnabled = memoryBalloonEnabled
    }

    /// Sensible starting values for a new machine of the given guest.
    public static func makeDefault(name: String, guest: GuestOperatingSystem) -> VMConfiguration {
        switch guest {
        case .linux:
            VMConfiguration(
                name: name,
                guest: .linux,
                boot: .efi,
                network: [NetworkDevice(label: "Network", attachment: .nat)],
                graphics: .virtio(scanouts: [DisplaySize(width: 1280, height: 800)]),
                keyboard: .usb,
                pointingDevice: .usbScreenCoordinate,
                serialPorts: [SerialPort(name: "console")]
            )
        case .macOS:
            VMConfiguration(
                name: name,
                guest: .macOS,
                boot: .macOS,
                cpuCount: 4,
                memoryMiB: 8192,
                network: [NetworkDevice(label: "Network", attachment: .nat)],
                graphics: .macDisplays([MacDisplay(width: 1920, height: 1200, pixelsPerInch: 144)]),
                keyboard: .mac,
                pointingDevice: .macTrackpad,
                clipboardSharing: true
            )
        }
    }

    /// Structural checks that do not need the framework. The framework's `validate()` runs later.
    public func structuralIssues() -> [String] {
        var issues: [String] = []
        if name.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append("The machine needs a name.")
        }
        if boot.requiredGuest != guest {
            issues.append("\(boot.displayName) boot needs a \(boot.requiredGuest.displayName) guest.")
        }
        if case .macDisplays = graphics, guest != .macOS {
            issues.append("Mac displays are only available for macOS guests.")
        }
        if case .virtio = graphics, guest == .macOS {
            issues.append("VirtIO graphics are not supported for macOS guests; use Mac displays.")
        }
        if cpuCount < 1 {
            issues.append("At least one CPU is required.")
        }
        if memoryMiB < 512 {
            issues.append("Memory must be at least 512 MiB.")
        }
        let macs = network.compactMap { $0.macAddress?.lowercased() }
        if Set(macs).count != macs.count {
            issues.append("Two network devices share the same MAC address.")
        }
        let tags = sharedFolders.map(\.tag)
        if Set(tags).count != tags.count {
            issues.append("Shared folder tags must be unique.")
        }
        for device in sharedFolders where device.mode != .rosetta && device.folders.isEmpty {
            issues.append("Shared folder “\(device.tag)” has no folders.")
        }
        if storage.isEmpty, boot != .macOS {
            issues.append("Add at least one disk or installer image.")
        }
        if case .linuxKernel(let kernel, let initramfs, _) = boot {
            if kernel.path.isEmpty { issues.append("Choose a Linux kernel image.") }
            if initramfs?.path.isEmpty == true { issues.append("The initial ramdisk path is empty; clear it or choose a file.") }
        }
        for device in sharedFolders where device.mode != .rosetta {
            for folder in device.folders where folder.reference.path.isEmpty {
                issues.append("Choose a host folder for “\(folder.name)”.")
            }
        }
        for device in storage {
            switch device.backing {
            case .externalImage(let ref, _, _, _), .blockDevice(let ref, _, _):
                if ref.path.isEmpty { issues.append("Choose a file for “\(device.label)”.") }
            default:
                break
            }
        }
        return issues
    }
}
