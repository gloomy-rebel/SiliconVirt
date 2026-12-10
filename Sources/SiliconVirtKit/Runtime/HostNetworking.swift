import Darwin
import Foundation
import vmnet

/// A datagram Unix socket bound to a temporary path and connected to an external switch.
/// Frames flow both ways, so the guest NIC behaves like a port on that switch.
final class DatagramSocket {
    let descriptor: Int32
    private let localPath: String

    private init(descriptor: Int32, localPath: String) {
        self.descriptor = descriptor
        self.localPath = localPath
    }

    static func connect(toPeerAt peerPath: String) throws -> DatagramSocket {
        let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw SiliconVirtError.socket("create", errno: errno) }

        let localPath = FileManager.default.temporaryDirectory
            .appending(path: "sv-\(UUID().uuidString.prefix(8)).sock").path
        do {
            var local = try sockaddrUn(path: localPath)
            guard bind(fd, withUnsafePointer(to: &local) { UnsafeRawPointer($0).assumingMemoryBound(to: sockaddr.self) },
                       socklen_t(MemoryLayout<sockaddr_un>.size)) == 0 else {
                throw SiliconVirtError.socket("bind", errno: errno)
            }
            var peer = try sockaddrUn(path: peerPath)
            guard Darwin.connect(fd, withUnsafePointer(to: &peer) { UnsafeRawPointer($0).assumingMemoryBound(to: sockaddr.self) },
                                 socklen_t(MemoryLayout<sockaddr_un>.size)) == 0 else {
                throw SiliconVirtError.socket("connect to \(peerPath)", errno: errno)
            }
        } catch {
            close(fd)
            unlink(localPath)
            throw error
        }
        return DatagramSocket(descriptor: fd, localPath: localPath)
    }

    deinit {
        close(descriptor)
        unlink(localPath)
    }

    private static func sockaddrUn(path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw SiliconVirtError.invalidConfiguration(["Socket path is too long: \(path)"])
        }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes.map { UInt8(bitPattern: $0) })
        }
        return address
    }
}

/// A vmnet network (shared NAT or host-only). Requires the com.apple.vm.networking entitlement.
final class VmnetNetwork {
    enum Mode {
        case shared
        case host
    }

    let reference: vmnet_network_ref

    private init(reference: vmnet_network_ref) {
        self.reference = reference
    }

    static func make(_ mode: Mode) throws -> VmnetNetwork {
        var status: vmnet_return_t = .VMNET_SUCCESS
        let operation: vmnet_mode_t = mode == .shared ? .VMNET_SHARED_MODE : .VMNET_HOST_MODE
        guard let configuration = vmnet_network_configuration_create(operation, &status),
              status == .VMNET_SUCCESS else {
            throw SiliconVirtError.vmnet("configuration", status: Int32(status.rawValue))
        }
        guard let network = vmnet_network_create(configuration, &status), status == .VMNET_SUCCESS else {
            throw SiliconVirtError.vmnet("network creation", status: Int32(status.rawValue))
        }
        return VmnetNetwork(reference: network)
    }
}
