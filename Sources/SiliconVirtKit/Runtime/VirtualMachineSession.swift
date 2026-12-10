import Foundation
import Observation
import Virtualization

/// The lifecycle state the UI shows. Mirrors `VZVirtualMachineState` plus the app's own long operations.
public enum MachineState: String, Sendable {
    case stopped
    case starting
    case running
    case paused
    case stopping
    case saving
    case restoring
    case installing
}

/// Owns one virtual machine: builds its configuration, runs it, and exposes its serial ports,
/// snapshots, and macOS installation to the UI. All members run on the main actor.
@MainActor
@Observable
public final class VirtualMachineSession {
    public private(set) var bundle: VMBundle
    public private(set) var configuration: VMConfiguration
    public private(set) var state: MachineState = .stopped
    public private(set) var lastError: String?
    /// The framework object for the running machine. Passed to `VZVirtualMachineView`.
    public private(set) var machine: VZVirtualMachine?
    /// Recent serial output per serial port id.
    public private(set) var serialTranscripts: [UUID: String] = [:]
    public private(set) var snapshots: [Snapshot] = []
    /// Fraction 0...1 while macOS is being installed.
    public private(set) var installProgress: Double = 0

    @ObservationIgnored private var resources = RuntimeResources()
    @ObservationIgnored private var stopDelegate: StopDelegate?
    @ObservationIgnored private var installProgressTask: Task<Void, Never>?
    private static let transcriptLimit = 200_000

    public init(bundle: VMBundle) throws {
        self.bundle = bundle
        self.configuration = try bundle.loadConfiguration()
        self.snapshots = SnapshotStore.list(in: bundle)
    }

    // MARK: Capabilities

    public var isEditable: Bool { state == .stopped }
    public var canStart: Bool { state == .stopped }
    public var canPause: Bool { state == .running }
    public var canResume: Bool { state == .paused }
    public var canStop: Bool { state == .running || state == .paused }
    public var isBusy: Bool { ![.stopped, .running, .paused].contains(state) }

    // MARK: Configuration

    /// Applies an edit and writes `vm.json`. Hardware can only change while the machine is stopped.
    public func update(_ change: (inout VMConfiguration) -> Void) throws {
        guard isEditable else {
            throw SiliconVirtError.invalidState("Stop “\(configuration.name)” before changing its hardware.")
        }
        var copy = configuration
        change(&copy)
        try bundle.saveConfiguration(copy)
        configuration = copy
    }

    /// Non-throwing variant for SwiftUI bindings. A refused edit is reported through `lastError`.
    public func edit(_ change: (inout VMConfiguration) -> Void) {
        do {
            try update(change)
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func clearError() {
        lastError = nil
    }

    public func reloadConfiguration() throws {
        configuration = try bundle.loadConfiguration()
        snapshots = SnapshotStore.list(in: bundle)
    }

    // MARK: Lifecycle

    public func start() async {
        guard canStart else { return }
        lastError = nil
        state = .starting
        do {
            let vm = try makeMachine()
            machine = vm
            startSerialReaders()
            try await vm.start()
            state = .running
        } catch {
            fail(error)
        }
    }

    public func pause() async {
        guard canPause, let vm = machine else { return }
        do {
            try await vm.pause()
            state = .paused
        } catch {
            fail(error)
        }
    }

    public func resume() async {
        guard canResume, let vm = machine else { return }
        do {
            try await vm.resume()
            state = .running
        } catch {
            fail(error)
        }
    }

    /// Asks the guest to shut down, as if the power button were pressed.
    public func requestShutdown() {
        guard canStop, let vm = machine else { return }
        do {
            try vm.requestStop()
            state = .stopping
        } catch {
            fail(error)
        }
    }

    /// Powers the machine off immediately, like pulling the plug.
    public func forceStop() async {
        guard canStop, let vm = machine else { return }
        do {
            try await vm.stop()
            machineStopped(error: nil)
        } catch {
            fail(error)
        }
    }

    // MARK: Serial

    public func sendSerial(_ text: String, to port: SerialPort) {
        guard port.attachment == .hostPipe else { return }
        let pipe = resources.serialPipe(for: port.id)
        try? pipe.input.fileHandleForWriting.write(contentsOf: Data(text.utf8))
    }

    public func clearSerialTranscript(for port: SerialPort) {
        serialTranscripts[port.id] = ""
    }

    private func startSerialReaders() {
        serialTranscripts.removeAll()
        for port in configuration.serialPorts where port.attachment == .hostPipe {
            let pipe = resources.serialPipe(for: port.id)
            let portID = port.id
            pipe.output.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    handle.readabilityHandler = nil
                    return
                }
                let text = String(decoding: data, as: UTF8.self)
                Task { @MainActor [weak self] in
                    self?.appendSerial(text, portID: portID)
                }
            }
        }
    }

    private func appendSerial(_ text: String, portID: UUID) {
        var transcript = (serialTranscripts[portID] ?? "") + text
        if transcript.count > Self.transcriptLimit {
            transcript = String(transcript.suffix(Self.transcriptLimit))
        }
        serialTranscripts[portID] = transcript
    }

    // MARK: Snapshots

    /// Saves the machine state to a new snapshot. Pauses briefly if the machine is running.
    public func takeSnapshot(named name: String) async {
        guard let vm = machine, canPause || canResume else {
            fail(SiliconVirtError.invalidState("Start the machine before taking a snapshot."))
            return
        }
        let wasRunning = state == .running
        state = .saving
        do {
            if wasRunning { try await vm.pause() }
            let snapshot = Snapshot(name: name.isEmpty ? "Snapshot" : name)
            try await vm.saveState(to: SnapshotStore.stateURL(for: snapshot, in: bundle))
            _ = try SnapshotStore.record(snapshot, in: bundle)
            snapshots = SnapshotStore.list(in: bundle)
            if wasRunning { try await vm.resume() }
            state = wasRunning ? .running : .paused
        } catch {
            fail(error)
        }
    }

    /// Starts a fresh machine and restores it from a snapshot, then resumes it.
    public func restoreSnapshot(_ snapshot: Snapshot) async {
        guard canStart else { return }
        lastError = nil
        state = .restoring
        do {
            let vm = try makeMachine()
            machine = vm
            startSerialReaders()
            try await vm.restoreState(from: SnapshotStore.stateURL(for: snapshot, in: bundle))
            try await vm.resume()
            state = .running
        } catch {
            fail(error)
        }
    }

    public func deleteSnapshot(_ snapshot: Snapshot) {
        do {
            try SnapshotStore.delete(snapshot, in: bundle)
            snapshots = SnapshotStore.list(in: bundle)
        } catch {
            fail(error)
        }
    }

    // MARK: macOS installation

    /// Provisions the platform from a restore image and installs macOS into the machine's disk.
    public func installMacOS(restoreImageURL: URL) async {
        guard canStart, configuration.guest == .macOS else {
            fail(SiliconVirtError.invalidState("macOS can only be installed into a stopped macOS machine."))
            return
        }
        lastError = nil
        state = .installing
        installProgress = 0
        do {
            let image = try await RestoreImageService.load(from: restoreImageURL)
            try MachineProvisioner.provisionMacOS(restoreImage: image, bundle: bundle)
            let vm = try makeMachine()
            machine = vm

            let installer = VZMacOSInstaller(virtualMachine: vm, restoringFromImageAt: restoreImageURL)
            installProgressTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    self?.installProgress = installer.progress.fractionCompleted
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            try await installer.install()
            installProgressTask?.cancel()
            installProgress = 1
            machine = nil
            state = .stopped
        } catch {
            installProgressTask?.cancel()
            fail(error)
        }
    }

    // MARK: Internals

    private func makeMachine() throws -> VZVirtualMachine {
        guard VZVirtualMachine.isSupported else {
            throw SiliconVirtError.unsupported("This host cannot run virtual machines. Check the virtualization entitlement and Apple silicon.")
        }
        resources.tearDown()
        resources = RuntimeResources()
        let vzConfiguration = try VirtualMachineBuilder.build(
            configuration: configuration,
            bundle: bundle,
            resources: resources
        )
        let vm = VZVirtualMachine(configuration: vzConfiguration)
        let delegate = StopDelegate(owner: self)
        stopDelegate = delegate
        vm.delegate = delegate
        return vm
    }

    fileprivate func machineStopped(error: Error?) {
        machine = nil
        state = .stopped
        resources.tearDown()
        if let error {
            lastError = error.localizedDescription
        }
    }

    private func fail(_ error: Error) {
        lastError = error.localizedDescription
        machine = nil
        state = .stopped
        resources.tearDown()
    }
}

/// Receives stop notifications from the framework and forwards them to the main-actor session.
private final class StopDelegate: NSObject, VZVirtualMachineDelegate {
    private weak var owner: VirtualMachineSession?

    init(owner: VirtualMachineSession) {
        self.owner = owner
    }

    func guestDidStop(_ virtualMachine: VZVirtualMachine) {
        Task { @MainActor [weak self] in
            self?.owner?.machineStopped(error: nil)
        }
    }

    func virtualMachine(_ virtualMachine: VZVirtualMachine, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.owner?.machineStopped(error: error)
        }
    }
}

extension VZVirtualMachine {
    /// Async wrapper for `saveMachineStateTo(url:completionHandler:)`. The machine must be paused.
    @MainActor
    func saveState(to url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            saveMachineStateTo(url: url) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    /// Async wrapper for `restoreMachineStateFrom(url:completionHandler:)`. The machine must be stopped.
    @MainActor
    func restoreState(from url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            restoreMachineStateFrom(url: url) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
}
