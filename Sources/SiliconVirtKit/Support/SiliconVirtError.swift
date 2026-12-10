import Foundation

public enum SiliconVirtError: LocalizedError, Equatable {
    case invalidConfiguration([String])
    case bundleNotFound(URL)
    case missingPlatformFile(String)
    case unsupported(String)
    case bookmarkUnresolvable(String)
    case vmnet(String, status: Int32)
    case socket(String, errno: Int32)
    case noRestoreImage
    case invalidState(String)

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let issues):
            "The machine configuration is invalid:\n• " + issues.joined(separator: "\n• ")
        case .bundleNotFound(let url):
            "No virtual machine was found at \(url.path)."
        case .missingPlatformFile(let name):
            "The platform file “\(name)” is missing. Recreate the machine."
        case .unsupported(let reason):
            "Not supported on this host: \(reason)"
        case .bookmarkUnresolvable(let name):
            "Could not reopen “\(name)”. Choose the file again."
        case .vmnet(let operation, let status):
            "vmnet \(operation) failed with status \(status). Shared and host-only networks need the com.apple.vm.networking entitlement."
        case .socket(let operation, let code):
            "Socket \(operation) failed (errno \(code))."
        case .noRestoreImage:
            "No macOS restore image was selected."
        case .invalidState(let reason):
            reason
        }
    }
}
