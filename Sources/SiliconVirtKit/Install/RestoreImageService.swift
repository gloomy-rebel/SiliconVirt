import Foundation
import Virtualization

/// Finds, downloads, and loads macOS restore images (IPSW files).
public enum RestoreImageService {

    /// The newest macOS restore image Apple lists as supported for this Mac.
    public static func latestSupported() async throws -> VZMacOSRestoreImage {
        try await withCheckedThrowingContinuation { continuation in
            VZMacOSRestoreImage.fetchLatestSupported { result in
                continuation.resume(with: result)
            }
        }
    }

    /// Opens a local IPSW file.
    public static func load(from url: URL) async throws -> VZMacOSRestoreImage {
        try await VZMacOSRestoreImage.image(from: url)
    }

    /// Downloads a restore image into `directory` and reports fractional progress (0...1).
    public static func download(
        _ remote: URL,
        into directory: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let delegate = DownloadDelegate(progress: progress)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let temporary = try await delegate.download(from: remote, session: session)
        let destination = directory.appending(path: remote.lastPathComponent.isEmpty ? "restore.ipsw" : remote.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let progressHandler: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var finishedFile: URL?

    init(progress: @escaping @Sendable (Double) -> Void) {
        self.progressHandler = progress
    }

    func download(from url: URL, session: URLSession) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        progressHandler(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The temporary file is deleted after this callback returns, so keep a copy first.
        let kept = FileManager.default.temporaryDirectory.appending(path: "siliconvirt-\(UUID().uuidString).ipsw")
        do {
            try FileManager.default.moveItem(at: location, to: kept)
            finishedFile = kept
        } catch {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let continuation else { return }
        self.continuation = nil
        if let error {
            continuation.resume(throwing: error)
        } else if let finishedFile {
            continuation.resume(returning: finishedFile)
        } else {
            continuation.resume(throwing: SiliconVirtError.unsupported("The download produced no file."))
        }
    }
}
