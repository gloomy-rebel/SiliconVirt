import SwiftUI
import UniformTypeIdentifiers
import SiliconVirtKit

/// A row that shows a chosen file or folder and opens the system file importer.
/// The chosen URL is stored as a security-scoped bookmark so the sandboxed app can reopen it later.
struct FileChooserField: View {
    let title: String
    @Binding var reference: FileReference?
    var contentTypes: [UTType] = [.data]
    var placeholder = "Not chosen"

    @State private var isImporting = false
    @State private var failure: String?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(reference?.path ?? placeholder)
                    .font(.callout)
                    .foregroundStyle(reference == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(reference?.path ?? placeholder)
                Button("Choose…") { isImporting = true }
                if reference != nil {
                    Button {
                        reference = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Clear")
                }
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: contentTypes) { result in
            switch result {
            case .success(let url):
                do {
                    reference = try BookmarkResolver.makeReference(for: url)
                } catch {
                    failure = error.localizedDescription
                }
            case .failure(let error):
                failure = error.localizedDescription
            }
        }
        .alert("Could not use that file", isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }
}
