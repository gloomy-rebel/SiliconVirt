import Foundation
import Observation
import SiliconVirtKit

/// Everything the New Machine sheet collects.
struct MachineDraft {
    enum LinuxBoot: String, CaseIterable, Identifiable {
        case efi = "UEFI with installer ISO"
        case kernel = "Linux kernel"
        var id: String { rawValue }
    }

    enum MacSource: String, CaseIterable, Identifiable {
        case download = "Download latest supported"
        case localFile = "Use an IPSW file"
        var id: String { rawValue }
    }

    var name = "New Machine"
    var guest: GuestOperatingSystem = .linux
    var cpuCount = 4
    var memoryGiB = 4
    var diskGiB = 32
    var linuxBoot: LinuxBoot = .efi
    var installerISO: FileReference?
    var kernel: FileReference?
    var initramfs: FileReference?
    var commandLine = "console=hvc0"
    var macSource: MacSource = .download
    var ipsw: FileReference?
}

/// Progress shown while a machine is being created or macOS is being downloaded.
struct CreationStatus: Equatable {
    var title: String
    var fraction: Double?
}

@MainActor
@Observable
final class AppModel {
    var bundles: [VMBundle] = []
    var selection: VMBundle.ID?
    var showingNewMachine = false
    var alertMessage: String?
    var creation: CreationStatus?
    /// Machine currently being renamed (drives the rename sheet).
    var renaming: VMBundle?
    /// Machine waiting for delete confirmation.
    var confirmingDelete: VMBundle?

    @ObservationIgnored private let library = VMLibrary()
    @ObservationIgnored private var sessions: [URL: VirtualMachineSession] = [:]

    init() {
        reload()
    }

    var selectedBundle: VMBundle? {
        bundles.first { $0.id == selection }
    }

    var selectedSession: VirtualMachineSession? {
        selectedBundle.flatMap { session(for: $0) }
    }

    var libraryPath: String { library.root.path }

    func reload() {
        do {
            bundles = try library.bundles()
            if selection == nil { selection = bundles.first?.id }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    /// Returns the live session for a bundle, creating it on first use.
    func session(for bundle: VMBundle) -> VirtualMachineSession? {
        if let existing = sessions[bundle.url] { return existing }
        do {
            let session = try VirtualMachineSession(bundle: bundle)
            sessions[bundle.url] = session
            return session
        } catch {
            alertMessage = error.localizedDescription
            return nil
        }
    }

    func createMachine(_ draft: MachineDraft) async {
        creation = CreationStatus(title: "Creating \(draft.name)…", fraction: nil)
        defer { creation = nil }
        do {
            var config = VMConfiguration.makeDefault(name: draft.name, guest: draft.guest)
            config.cpuCount = draft.cpuCount
            config.memoryMiB = UInt64(draft.memoryGiB) * 1024
            config.storage = [
                StorageDevice(label: "Disk", interface: .virtioBlock,
                              backing: .diskImage(relativePath: "disk0.img", readOnly: false, caching: .automatic, sync: .full)),
            ]

            if draft.guest == .linux {
                switch draft.linuxBoot {
                case .efi:
                    config.boot = .efi
                    if let iso = draft.installerISO {
                        config.storage.append(StorageDevice(
                            label: "Installer", interface: .usbMassStorage,
                            backing: .externalImage(iso, readOnly: true, caching: .cached, sync: .full)))
                    }
                case .kernel:
                    guard let kernel = draft.kernel else {
                        throw SiliconVirtError.invalidConfiguration(["Choose a Linux kernel image."])
                    }
                    config.boot = .linuxKernel(kernel: kernel, initramfs: draft.initramfs, commandLine: draft.commandLine)
                }
            }

            let bundle = try library.create(config)
            try DiskImage.createSparseRaw(at: bundle.diskURL(relativePath: "disk0.img"), gibibytes: draft.diskGiB)
            if draft.guest == .linux {
                try MachineProvisioner.provisionLinux(configuration: config, bundle: bundle)
            }
            reload()
            selection = bundle.id

            if draft.guest == .macOS {
                let ipswURL: URL
                switch draft.macSource {
                case .download:
                    creation = CreationStatus(title: "Finding the latest macOS…", fraction: nil)
                    let image = try await RestoreImageService.latestSupported()
                    creation = CreationStatus(title: "Downloading \(image.buildVersion)…", fraction: 0)
                    ipswURL = try await RestoreImageService.download(image.url, into: bundle.restoreDirectory) { [weak self] fraction in
                        Task { @MainActor in self?.creation?.fraction = fraction }
                    }
                case .localFile:
                    guard let ipsw = draft.ipsw else {
                        throw SiliconVirtError.noRestoreImage
                    }
                    ipswURL = try BookmarkResolver.resolve(ipsw)
                }
                creation = CreationStatus(title: "Installing macOS…", fraction: 0)
                if let session = session(for: bundle) {
                    await session.installMacOS(restoreImageURL: ipswURL)
                    if let error = session.lastError {
                        alertMessage = error
                    }
                }
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func start(_ bundle: VMBundle) {
        guard let session = session(for: bundle) else { return }
        Task { await session.start() }
    }

    func stop(_ bundle: VMBundle, force: Bool) {
        guard let session = session(for: bundle) else { return }
        if force {
            Task { await session.forceStop() }
        } else {
            session.requestShutdown()
        }
    }

    func duplicate(_ bundle: VMBundle) {
        do {
            let name = (try bundle.loadConfiguration().name) + " Copy"
            let copy = try library.duplicate(bundle, named: name)
            reload()
            selection = copy.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func rename(_ bundle: VMBundle, to name: String) {
        if let session = sessions[bundle.url], session.state != .stopped {
            alertMessage = "Stop “\(bundle.name)” before renaming it."
            return
        }
        do {
            sessions[bundle.url] = nil
            let renamed = try library.rename(bundle, to: name)
            reload()
            selection = renamed.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func delete(_ bundle: VMBundle) {
        if let session = sessions[bundle.url], session.state != .stopped {
            alertMessage = "Stop “\(bundle.name)” before deleting it."
            return
        }
        do {
            try library.delete(bundle)
            sessions[bundle.url] = nil
            if selection == bundle.id { selection = nil }
            reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}
