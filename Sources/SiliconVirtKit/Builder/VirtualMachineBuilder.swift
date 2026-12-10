import Foundation
import Virtualization

/// Converts a `VMConfiguration` and its bundle into a validated `VZVirtualMachineConfiguration`.
public enum VirtualMachineBuilder {

    public static func build(
        configuration: VMConfiguration,
        bundle: VMBundle,
        resources: RuntimeResources,
        validateWithFramework: Bool = true
    ) throws -> VZVirtualMachineConfiguration {
        let issues = configuration.structuralIssues()
        guard issues.isEmpty else { throw SiliconVirtError.invalidConfiguration(issues) }

        let vz = VZVirtualMachineConfiguration()
        vz.cpuCount = configuration.cpuCount
        vz.memorySize = configuration.memoryMiB * 1024 * 1024

        vz.platform = try makePlatform(for: configuration, bundle: bundle)
        vz.bootLoader = try makeBootLoader(for: configuration, bundle: bundle)

        vz.storageDevices = try configuration.storage.compactMap { try makeStorage($0, bundle: bundle) }
        vz.networkDevices = try configuration.network.map { try makeNetwork($0, resources: resources) }
        vz.directorySharingDevices = try configuration.sharedFolders.map(makeSharedFolder)
        vz.graphicsDevices = makeGraphics(configuration.graphics)
        vz.audioDevices = makeAudio(configuration.audio)
        vz.keyboards = [makeKeyboard(configuration.keyboard)]
        vz.pointingDevices = [makePointing(configuration.pointingDevice)]
        vz.serialPorts = try configuration.serialPorts.map { try makeSerialPort($0, bundle: bundle, resources: resources) }

        var usbDevices: [VZUSBDeviceConfiguration] = []
        for device in configuration.storage where device.interface == .usbMassStorage {
            usbDevices.append(VZUSBMassStorageDeviceConfiguration(attachment: try makeAttachment(device.backing, bundle: bundle)))
        }
        if configuration.usbControllerEnabled || !usbDevices.isEmpty {
            let controller = VZXHCIControllerConfiguration()
            controller.usbDevices = usbDevices
            vz.usbControllers = [controller]
        }

        if configuration.clipboardSharing {
            vz.consoleDevices = [makeClipboardConsole()]
        }

        if configuration.vsockEnabled {
            vz.socketDevices = [VZVirtioSocketDeviceConfiguration()]
        }
        if configuration.entropyEnabled {
            vz.entropyDevices = [VZVirtioEntropyDeviceConfiguration()]
        }
        if configuration.memoryBalloonEnabled {
            vz.memoryBalloonDevices = [VZVirtioTraditionalMemoryBalloonDeviceConfiguration()]
        }

        // Framework validation needs the com.apple.security.virtualization entitlement,
        // so pure unit tests skip it.
        if validateWithFramework {
            try vz.validate()
        }
        return vz
    }

    // MARK: Platform

    static func makePlatform(for configuration: VMConfiguration, bundle: VMBundle) throws -> VZPlatformConfiguration {
        switch configuration.guest {
        case .linux:
            let platform = VZGenericPlatformConfiguration()
            let identifierData = try read(bundle.machineIdentifierURL)
            guard let identifier = VZGenericMachineIdentifier(dataRepresentation: identifierData) else {
                throw SiliconVirtError.missingPlatformFile("machine-identifier.bin")
            }
            platform.machineIdentifier = identifier
            return platform

        case .macOS:
            let platform = VZMacPlatformConfiguration()
            let modelData = try read(bundle.hardwareModelURL)
            guard let model = VZMacHardwareModel(dataRepresentation: modelData) else {
                throw SiliconVirtError.missingPlatformFile("hardware-model.bin")
            }
            let identifierData = try read(bundle.machineIdentifierURL)
            guard let identifier = VZMacMachineIdentifier(dataRepresentation: identifierData) else {
                throw SiliconVirtError.missingPlatformFile("machine-identifier.bin")
            }
            platform.hardwareModel = model
            platform.machineIdentifier = identifier
            platform.auxiliaryStorage = VZMacAuxiliaryStorage(url: bundle.auxiliaryStorageURL)
            return platform
        }
    }

    // MARK: Boot

    static func makeBootLoader(for configuration: VMConfiguration, bundle: VMBundle) throws -> VZBootLoader {
        switch configuration.boot {
        case .efi:
            let loader = VZEFIBootLoader()
            loader.variableStore = VZEFIVariableStore(url: bundle.efiVariableStoreURL)
            return loader

        case .linuxKernel(let kernel, let initramfs, let commandLine):
            let loader = VZLinuxBootLoader(kernelURL: try BookmarkResolver.resolve(kernel))
            loader.commandLine = commandLine
            if let initramfs {
                loader.initialRamdiskURL = try BookmarkResolver.resolve(initramfs)
            }
            return loader

        case .macOS:
            return VZMacOSBootLoader()
        }
    }

    // MARK: Storage

    static func makeStorage(_ device: StorageDevice, bundle: VMBundle) throws -> VZStorageDeviceConfiguration? {
        guard device.interface != .usbMassStorage else { return nil }
        let attachment = try makeAttachment(device.backing, bundle: bundle)
        switch device.interface {
        case .virtioBlock: return VZVirtioBlockDeviceConfiguration(attachment: attachment)
        case .nvme: return VZNVMExpressControllerDeviceConfiguration(attachment: attachment)
        case .usbMassStorage: return nil
        }
    }

    static func makeAttachment(_ backing: StorageBacking, bundle: VMBundle) throws -> VZStorageDeviceAttachment {
        switch backing {
        case .diskImage(let path, let readOnly, let caching, let sync):
            return try VZDiskImageStorageDeviceAttachment(
                url: bundle.diskURL(relativePath: path),
                readOnly: readOnly,
                cachingMode: caching.vz,
                synchronizationMode: sync.vzImage
            )

        case .externalImage(let reference, let readOnly, let caching, let sync):
            return try VZDiskImageStorageDeviceAttachment(
                url: try BookmarkResolver.resolve(reference),
                readOnly: readOnly,
                cachingMode: caching.vz,
                synchronizationMode: sync.vzImage
            )

        case .blockDevice(let reference, let readOnly, let sync):
            let url = try BookmarkResolver.resolve(reference)
            let handle = try FileHandle(forUpdating: url)
            return try VZDiskBlockDeviceStorageDeviceAttachment(
                fileHandle: handle,
                readOnly: readOnly,
                synchronizationMode: sync.vzBlock
            )

        case .networkBlock(let url, let timeout, let readOnly, let sync):
            return try VZNetworkBlockDeviceStorageDeviceAttachment(
                url: url,
                timeout: timeout,
                isForcedReadOnly: readOnly,
                synchronizationMode: sync.vzBlock
            )
        }
    }

    // MARK: Network

    static func makeNetwork(_ device: NetworkDevice, resources: RuntimeResources) throws -> VZNetworkDeviceConfiguration {
        let network = VZVirtioNetworkDeviceConfiguration()
        network.attachment = try makeNetworkAttachment(device.attachment, resources: resources)
        if let mac = device.macAddress {
            guard let address = VZMACAddress(string: mac) else {
                throw SiliconVirtError.invalidConfiguration(["“\(mac)” is not a valid MAC address."])
            }
            network.macAddress = address
        }
        return network
    }

    static func makeNetworkAttachment(_ attachment: NetworkAttachment, resources: RuntimeResources) throws -> VZNetworkDeviceAttachment {
        switch attachment {
        case .nat:
            return VZNATNetworkDeviceAttachment()

        case .bridged(let identifier):
            guard let interface = VZBridgedNetworkInterface.networkInterfaces.first(where: { $0.identifier == identifier }) else {
                throw SiliconVirtError.unsupported("Bridged interface “\(identifier)” is not available.")
            }
            return VZBridgedNetworkDeviceAttachment(interface: interface)

        case .unixDatagram(let peerPath, let mtu):
            let socket = try DatagramSocket.connect(toPeerAt: peerPath)
            resources.retain(socket)
            let handle = FileHandle(fileDescriptor: socket.descriptor, closeOnDealloc: false)
            let attachment = VZFileHandleNetworkDeviceAttachment(fileHandle: handle)
            attachment.maximumTransmissionUnit = mtu
            return attachment

        case .vmnetShared, .vmnetHost:
            let mode: VmnetNetwork.Mode = attachment == .vmnetShared ? .shared : .host
            let network = try VmnetNetwork.make(mode)
            resources.retain(network)
            return VZVmnetNetworkDeviceAttachment(network: network.reference)
        }
    }

    // MARK: Shared folders

    static func makeSharedFolder(_ device: SharedFolderDevice) throws -> VZDirectorySharingDeviceConfiguration {
        let fs = VZVirtioFileSystemDeviceConfiguration(tag: device.tag)
        switch device.mode {
        case .single:
            guard let folder = device.folders.first else {
                throw SiliconVirtError.invalidConfiguration(["Shared folder “\(device.tag)” has no folder."])
            }
            fs.share = VZSingleDirectoryShare(directory: try sharedDirectory(folder))

        case .multiple:
            var directories: [String: VZSharedDirectory] = [:]
            for folder in device.folders {
                directories[folder.name] = try sharedDirectory(folder)
            }
            fs.share = VZMultipleDirectoryShare(directories: directories)

        case .rosetta:
            guard VZLinuxRosettaDirectoryShare.availability == .installed else {
                throw SiliconVirtError.unsupported("Rosetta for Linux is not installed. Install it from the shared folder editor.")
            }
            fs.share = try VZLinuxRosettaDirectoryShare()
        }
        return fs
    }

    static func sharedDirectory(_ folder: SharedFolder) throws -> VZSharedDirectory {
        VZSharedDirectory(url: try BookmarkResolver.resolve(folder.reference), readOnly: folder.readOnly)
    }

    // MARK: Graphics, audio, input

    static func makeGraphics(_ graphics: GraphicsConfiguration) -> [VZGraphicsDeviceConfiguration] {
        switch graphics {
        case .none:
            return []
        case .virtio(let scanouts):
            let device = VZVirtioGraphicsDeviceConfiguration()
            device.scanouts = scanouts.map {
                VZVirtioGraphicsScanoutConfiguration(widthInPixels: $0.width, heightInPixels: $0.height)
            }
            return [device]
        case .macDisplays(let displays):
            let device = VZMacGraphicsDeviceConfiguration()
            device.displays = displays.map {
                VZMacGraphicsDisplayConfiguration(widthInPixels: $0.width, heightInPixels: $0.height, pixelsPerInch: $0.pixelsPerInch)
            }
            return [device]
        }
    }

    static func makeAudio(_ audio: AudioConfiguration) -> [VZAudioDeviceConfiguration] {
        guard audio.outputEnabled || audio.inputEnabled else { return [] }
        let sound = VZVirtioSoundDeviceConfiguration()
        var streams: [VZVirtioSoundDeviceStreamConfiguration] = []
        if audio.outputEnabled {
            let output = VZVirtioSoundDeviceOutputStreamConfiguration()
            output.sink = VZHostAudioOutputStreamSink()
            streams.append(output)
        }
        if audio.inputEnabled {
            let input = VZVirtioSoundDeviceInputStreamConfiguration()
            input.source = VZHostAudioInputStreamSource()
            streams.append(input)
        }
        sound.streams = streams
        return [sound]
    }

    static func makeKeyboard(_ kind: KeyboardKind) -> VZKeyboardConfiguration {
        switch kind {
        case .mac: VZMacKeyboardConfiguration()
        case .usb: VZUSBKeyboardConfiguration()
        }
    }

    static func makePointing(_ kind: PointingKind) -> VZPointingDeviceConfiguration {
        switch kind {
        case .macTrackpad: VZMacTrackpadConfiguration()
        case .usbScreenCoordinate: VZUSBScreenCoordinatePointingDeviceConfiguration()
        }
    }

    // MARK: Serial and clipboard

    static func makeSerialPort(_ port: SerialPort, bundle: VMBundle, resources: RuntimeResources) throws -> VZSerialPortConfiguration {
        let config = VZVirtioConsoleDeviceSerialPortConfiguration()
        switch port.attachment {
        case .none:
            config.attachment = nil
        case .logFile:
            let logURL = bundle.serialLogURL(for: port)
            try FileManager.default.createDirectory(at: bundle.logsDirectory, withIntermediateDirectories: true)
            config.attachment = try VZFileSerialPortAttachment(url: logURL, append: true)
        case .hostPipe:
            let pipe = resources.serialPipe(for: port.id)
            config.attachment = VZFileHandleSerialPortAttachment(
                fileHandleForReading: pipe.input.fileHandleForReading,
                fileHandleForWriting: pipe.output.fileHandleForWriting
            )
        }
        return config
    }

    static func makeClipboardConsole() -> VZVirtioConsoleDeviceConfiguration {
        let spice = VZSpiceAgentPortAttachment()
        spice.sharesClipboard = true
        let port = VZVirtioConsolePortConfiguration()
        port.name = VZSpiceAgentPortAttachment.spiceAgentPortName
        port.attachment = spice
        let console = VZVirtioConsoleDeviceConfiguration()
        console.ports[0] = port
        return console
    }

    // MARK: Helpers

    static func read(_ url: URL) throws -> Data {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SiliconVirtError.missingPlatformFile(url.lastPathComponent)
        }
        return try Data(contentsOf: url)
    }
}

// MARK: - Model to framework mappings

extension DiskCachingMode {
    var vz: VZDiskImageCachingMode {
        switch self {
        case .automatic: .automatic
        case .uncached: .uncached
        case .cached: .cached
        }
    }
}

extension DiskSynchronizationMode {
    var vzImage: VZDiskImageSynchronizationMode {
        switch self {
        case .full: .full
        case .fsync: .fsync
        case .none: .none
        }
    }

    /// Block attachments only offer `full` and `none`; `fsync` maps to `full`, the safer choice.
    var vzBlock: VZDiskSynchronizationMode {
        switch self {
        case .full, .fsync: .full
        case .none: .none
        }
    }
}
