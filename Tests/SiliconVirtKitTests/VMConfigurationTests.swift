import Foundation
import Testing
@testable import SiliconVirtKit

@Suite("VMConfiguration model")
struct VMConfigurationTests {

    static func fullLinuxMachine() -> VMConfiguration {
        var config = VMConfiguration.makeDefault(name: "Debian", guest: .linux)
        config.notes = "Test machine"
        config.cpuCount = 4
        config.memoryMiB = 8192
        config.storage = [
            StorageDevice(label: "Disk", interface: .virtioBlock,
                          backing: .diskImage(relativePath: "disk0.img", readOnly: false, caching: .automatic, sync: .full)),
            StorageDevice(label: "ISO", interface: .usbMassStorage,
                          backing: .externalImage(FileReference(path: "/tmp/debian.iso"), readOnly: true, caching: .cached, sync: .none)),
            StorageDevice(label: "NVMe", interface: .nvme,
                          backing: .networkBlock(url: URL(string: "nbd://127.0.0.1:10809")!, timeoutSeconds: 30, readOnly: false, sync: .fsync)),
        ]
        config.network = [
            NetworkDevice(label: "NAT", attachment: .nat, macAddress: "02:00:00:00:00:01"),
            NetworkDevice(label: "Switch", attachment: .unixDatagram(peerSocketPath: "/tmp/switch.sock", maximumTransmissionUnit: 1500)),
            NetworkDevice(label: "Bridge", attachment: .bridged(interfaceIdentifier: "en0")),
            NetworkDevice(label: "Shared", attachment: .vmnetShared),
        ]
        config.sharedFolders = [
            SharedFolderDevice(tag: "share", mode: .multiple, folders: [
                SharedFolder(name: "Projects", reference: FileReference(path: "/tmp/projects"), readOnly: false),
            ]),
            SharedFolderDevice(tag: "rosetta", mode: .rosetta),
        ]
        config.graphics = .virtio(scanouts: [DisplaySize(width: 1920, height: 1080)])
        config.audio = AudioConfiguration(outputEnabled: true, inputEnabled: true)
        config.serialPorts = [SerialPort(name: "console", attachment: .logFile), SerialPort(name: "pipe")]
        config.usbControllerEnabled = true
        config.clipboardSharing = true
        return config
    }

    @Test("Full configuration survives a JSON round trip")
    func codableRoundTrip() throws {
        let original = Self.fullLinuxMachine()
        let data = try VMBundle.encoder.encode(original)
        let decoded = try VMBundle.decoder.decode(VMConfiguration.self, from: data)
        #expect(decoded == original)
    }

    @Test("Default macOS machine uses Mac graphics and boot loader")
    func macDefaults() {
        let config = VMConfiguration.makeDefault(name: "Sonoma", guest: .macOS)
        #expect(config.boot == .macOS)
        #expect(config.keyboard == .mac)
        #expect(config.pointingDevice == .macTrackpad)
        if case .macDisplays = config.graphics {} else {
            Issue.record("Expected Mac displays for a macOS guest")
        }
        #expect(config.structuralIssues().isEmpty || config.storage.isEmpty)
    }

    @Test("New machines get one automatic NAT network device for both guests")
    func defaultNetworkIsNAT() {
        for guest in [GuestOperatingSystem.linux, .macOS] {
            let config = VMConfiguration.makeDefault(name: "Fresh", guest: guest)
            #expect(config.network.count == 1)
            #expect(config.network.first?.attachment == .nat)
            #expect(config.network.first?.macAddress == nil)
        }
    }

    @Test("A Linux boot on a macOS guest is reported")
    func bootGuestMismatch() {
        var config = VMConfiguration.makeDefault(name: "Mismatch", guest: .macOS)
        config.boot = .efi
        config.storage = [StorageDevice(label: "d", interface: .virtioBlock,
                                        backing: .diskImage(relativePath: "d.img", readOnly: false, caching: .automatic, sync: .full))]
        let issues = config.structuralIssues()
        #expect(issues.contains { $0.contains("needs a Linux guest") })
    }

    @Test("Duplicate MAC addresses and shared folder tags are reported")
    func duplicates() {
        var config = VMConfiguration.makeDefault(name: "Dupes", guest: .linux)
        config.storage = [StorageDevice(label: "d", interface: .virtioBlock,
                                        backing: .diskImage(relativePath: "d.img", readOnly: false, caching: .automatic, sync: .full))]
        config.network = [
            NetworkDevice(label: "a", attachment: .nat, macAddress: "02:00:00:00:00:AA"),
            NetworkDevice(label: "b", attachment: .nat, macAddress: "02:00:00:00:00:aa"),
        ]
        config.sharedFolders = [
            SharedFolderDevice(tag: "x", mode: .single, folders: [SharedFolder(name: "x", reference: FileReference(path: "/tmp"))]),
            SharedFolderDevice(tag: "x", mode: .single, folders: [SharedFolder(name: "x", reference: FileReference(path: "/tmp"))]),
        ]
        let issues = config.structuralIssues()
        #expect(issues.contains { $0.contains("MAC") })
        #expect(issues.contains { $0.contains("tags must be unique") })
    }

    @Test("Empty name and missing disks are reported")
    func emptyMachine() {
        let config = VMConfiguration.makeDefault(name: "   ", guest: .linux)
        let issues = config.structuralIssues()
        #expect(issues.contains { $0.contains("needs a name") })
        #expect(issues.contains { $0.contains("at least one disk") })
    }

    @Test("Shared folder devices need folders unless they are Rosetta")
    func sharedFolderRules() {
        var config = VMConfiguration.makeDefault(name: "Share", guest: .linux)
        config.storage = [StorageDevice(label: "d", interface: .virtioBlock,
                                        backing: .diskImage(relativePath: "d.img", readOnly: false, caching: .automatic, sync: .full))]
        config.sharedFolders = [SharedFolderDevice(tag: "empty", mode: .single)]
        #expect(config.structuralIssues().contains { $0.contains("has no folders") })
        config.sharedFolders = [SharedFolderDevice(tag: "rosetta", mode: .rosetta)]
        #expect(config.structuralIssues().isEmpty)
    }
}
