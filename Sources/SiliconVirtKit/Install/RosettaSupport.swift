import Foundation
import Virtualization

/// Rosetta for Linux lets Linux guests run x86_64 binaries through a shared directory.
public enum RosettaSupport {
    public static var availability: VZLinuxRosettaAvailability {
        VZLinuxRosettaDirectoryShare.availability
    }

    /// Downloads and installs Rosetta on the host. Requires a network connection and an administrator.
    @MainActor
    public static func install() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            VZLinuxRosettaDirectoryShare.installRosetta { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    public static var description: String {
        switch availability {
        case .notSupported: "Not supported on this host."
        case .notInstalled: "Available but not installed."
        case .installed: "Installed."
        @unknown default: "Unknown."
        }
    }
}
