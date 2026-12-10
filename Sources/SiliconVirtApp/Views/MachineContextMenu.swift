import SwiftUI
import SiliconVirtKit

/// Right-click actions for a machine in the sidebar.
/// Sheets and dialogs are presented from `ContentView` through `AppModel`, because a menu
/// closes as soon as it is used and would take a sheet attached to it along.
struct MachineContextMenu: View {
    let bundle: VMBundle
    let session: VirtualMachineSession
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Start") {
            model.start(bundle)
        }
        .disabled(!session.canStart)

        Button("Shut Down") {
            model.stop(bundle, force: false)
        }
        .disabled(!session.canStop)

        Button("Force Stop") {
            model.stop(bundle, force: true)
        }
        .disabled(!session.canStop)

        Divider()

        Button("Rename…") {
            model.renaming = bundle
        }
        .disabled(!session.isEditable)

        Button("Duplicate") {
            model.duplicate(bundle)
        }
        .disabled(!session.isEditable)

        Divider()

        Button("Delete…", role: .destructive) {
            model.confirmingDelete = bundle
        }
    }
}
