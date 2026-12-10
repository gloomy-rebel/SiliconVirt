import Foundation
import Testing
import Virtualization
@testable import SiliconVirtKit

@Suite("Configuration builder")
struct BuilderTests {

    static func linuxBundle() throws -> (VMBundle, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "svbuild-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var config = VMConfiguration.makeDefault(name: "Build", guest: .linux)
        config.storage = [
            StorageDevice(label: "Disk", interface: .virtioBlock,
                          backing: .diskImage(relativePath: "disk0.img", readOnly: false, caching: .automatic, sync: .full)),
        ]
        config.network = [NetworkDevice(label: "NAT", attachment: .nat, macAddress: "02:11:22:33:44:55")]
        config.sharedFolders = [
            SharedFolderDevice(tag: "work", mode: .single, folders: [
                SharedFolder(name: "work", reference: FileReference(path: root.path), readOnly: true),
            ]),
        ]
        config.serialPorts = [SerialPort(name: "console", attachment: .hostPipe)]
        config.clipboardSharing = true
        let bundle = try VMBundle.create(at: root.appending(path: "Build.svvm"), configuration: config)
        try DiskImage.createSparseRaw(at: bundle.diskURL(relativePath: "disk0.img"), gibibytes: 1)
        try MachineProvisioner.provisionLinux(configuration: config, bundle: bundle)
        return (bundle, root)
    }

    @Test("Linux machine maps to a framework configuration with matching devices")
    func linuxMapping() throws {
        let (bundle, root) = try Self.linuxBundle()
        defer { try? FileManager.default.removeItem(at: root) }
        let config = try bundle.loadConfiguration()

        let vz = try VirtualMachineBuilder.build(configuration: config, bundle: bundle, resources: RuntimeResources(), validateWithFramework: false)

        #expect(vz.cpuCount == config.cpuCount)
        #expect(vz.memorySize == config.memoryMiB * 1024 * 1024)
        #expect(vz.storageDevices.count == 1)
        #expect(vz.networkDevices.count == 1)
        #expect(vz.directorySharingDevices.count == 1)
        #expect(vz.serialPorts.count == 1)
        #expect(vz.consoleDevices.count == 1)
        #expect(vz.socketDevices.count == 1)
        #expect(vz.entropyDevices.count == 1)
        #expect(vz.memoryBalloonDevices.count == 1)
        #expect(vz.bootLoader is VZEFIBootLoader)
        #expect(vz.platform is VZGenericPlatformConfiguration)
    }

    @Test("Missing platform identity is reported with a clear error")
    func missingPlatform() throws {
        let (bundle, root) = try Self.linuxBundle()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.removeItem(at: bundle.machineIdentifierURL)
        let config = try bundle.loadConfiguration()

        #expect(throws: SiliconVirtError.missingPlatformFile("machine-identifier.bin")) {
            try VirtualMachineBuilder.build(configuration: config, bundle: bundle, resources: RuntimeResources(), validateWithFramework: false)
        }
    }

    @Test("Structural issues stop the build before the framework is called")
    func refusesInvalidMachine() throws {
        let (bundle, root) = try Self.linuxBundle()
        defer { try? FileManager.default.removeItem(at: root) }
        var config = try bundle.loadConfiguration()
        config.cpuCount = 0

        #expect(throws: SiliconVirtError.self) {
            try VirtualMachineBuilder.build(configuration: config, bundle: bundle, resources: RuntimeResources(), validateWithFramework: false)
        }
    }

    @Test("Hardware MAC strings parse and invalid ones are rejected")
    func macAddresses() {
        #expect(VZMACAddress(string: "02:00:00:00:00:01") != nil)
        #expect(VZMACAddress(string: "not-a-mac") == nil)
    }
}
