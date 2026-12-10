import Foundation

/// Creates raw disk images. Sparse files use almost no space until the guest writes to them.
public enum DiskImage {
    public static func createSparseRaw(at url: URL, gibibytes: Int) throws {
        guard gibibytes > 0 else {
            throw SiliconVirtError.invalidConfiguration(["Disk size must be at least 1 GiB."])
        }
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard fm.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: UInt64(gibibytes) * 1024 * 1024 * 1024)
    }

    /// Size in bytes of a file on disk (logical size, not allocated blocks).
    public static func logicalSize(of url: URL) -> UInt64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.uint64Value
    }
}
