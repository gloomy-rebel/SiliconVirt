import SwiftUI
import SiliconVirtKit

/// Renames a stopped machine. The name is shown in the sidebar, and the bundle folder is renamed to match.
struct RenameMachineSheet: View {
    let bundle: VMBundle
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name: String

    init(bundle: VMBundle) {
        self.bundle = bundle
        _name = State(initialValue: (try? bundle.loadConfiguration().name) ?? bundle.name)
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rename Machine").font(.title2.bold())
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(commit)
            Text("The machine's folder in the library is renamed to match.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Rename", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!isValid)
            }
        }
        .padding(24)
        .frame(width: 400)
    }

    private func commit() {
        guard isValid else { return }
        model.rename(bundle, to: name)
        dismiss()
    }
}
