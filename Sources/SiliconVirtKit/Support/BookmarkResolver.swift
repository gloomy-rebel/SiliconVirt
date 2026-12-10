import Foundation

/// Turns user-chosen files into security-scoped references and back.
///
/// The sandboxed app receives access to a file only while it holds the scope,
/// so resolved URLs stay accessible for the lifetime of the process.
public enum BookmarkResolver {
    /// Call with a URL from a file importer or open panel.
    public static func makeReference(for url: URL) throws -> FileReference {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        return FileReference(path: url.path, bookmark: data)
    }

    /// Resolves a reference to a URL and starts security-scoped access.
    public static func resolve(_ reference: FileReference) throws -> URL {
        guard let bookmark = reference.bookmark else {
            return reference.url
        }
        var stale = false
        let url = try URL(
            resolvingBookmarkData: bookmark,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        guard url.startAccessingSecurityScopedResource() || FileManager.default.isReadableFile(atPath: url.path) else {
            throw SiliconVirtError.bookmarkUnresolvable(reference.displayName)
        }
        return url
    }
}
