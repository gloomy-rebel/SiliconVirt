import Foundation
import Virtualization

/// Host-side objects that must outlive the configuration: pipes for serial ports,
/// Unix datagram sockets for file-handle networks, and vmnet networks.
///
/// One instance belongs to one running session. Its pipes are what the UI reads and writes.
public final class RuntimeResources {
    public struct SerialPipe {
        /// Written by the app; the guest reads from it (serial input).
        public let input: Pipe
        /// Written by the guest; the app reads from it (serial output).
        public let output: Pipe
    }

    public private(set) var serialPipes: [UUID: SerialPipe] = [:]
    private var retained: [AnyObject] = []

    public init() {}

    public func serialPipe(for portID: UUID) -> SerialPipe {
        if let existing = serialPipes[portID] { return existing }
        let pipe = SerialPipe(input: Pipe(), output: Pipe())
        serialPipes[portID] = pipe
        return pipe
    }

    /// Keeps a host object alive for as long as the session runs.
    public func retain(_ object: AnyObject) {
        retained.append(object)
    }

    /// Closes every pipe and drops retained objects. Called when the VM is discarded.
    public func tearDown() {
        for pipe in serialPipes.values {
            try? pipe.input.fileHandleForWriting.close()
            try? pipe.output.fileHandleForReading.close()
        }
        serialPipes.removeAll()
        retained.removeAll()
    }
}
