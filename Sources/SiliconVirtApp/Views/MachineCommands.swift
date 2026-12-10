import SwiftUI
import SiliconVirtKit
import Virtualization

/// Menu bar commands. They act on the machine selected in the sidebar.
struct MachineCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Machine…") {
                model.showingNewMachine = true
            }
            .keyboardShortcut("n")
        }

        CommandMenu("Machine") {
            Button("Start") {
                guard let session = model.selectedSession else { return }
                Task { await session.start() }
            }
            .keyboardShortcut("r")
            .disabled(!(model.selectedSession?.canStart ?? false))

            Divider()

            Button("Pause") {
                guard let session = model.selectedSession else { return }
                Task { await session.pause() }
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(!(model.selectedSession?.canPause ?? false))

            Button("Resume") {
                guard let session = model.selectedSession else { return }
                Task { await session.resume() }
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(!(model.selectedSession?.canResume ?? false))

            Button("Shut Down") {
                model.selectedSession?.requestShutdown()
            }
            .keyboardShortcut(".")
            .disabled(!(model.selectedSession?.canStop ?? false))

            Button("Force Stop") {
                guard let session = model.selectedSession else { return }
                Task { await session.forceStop() }
            }
            .keyboardShortcut(".", modifiers: [.command, .option])
            .disabled(!(model.selectedSession?.canStop ?? false))

            Divider()

            Button("Save Snapshot…") {
                guard let session = model.selectedSession else { return }
                Task { await session.takeSnapshot(named: "Snapshot \(Date.now.formatted(date: .abbreviated, time: .shortened))") }
            }
            .disabled(!(model.selectedSession.map { $0.canPause || $0.canResume } ?? false))

            Divider()

            Button("Show in Finder") {
                guard let bundle = model.selectedBundle else { return }
                NSWorkspace.shared.activateFileViewerSelecting([bundle.url])
            }
            .disabled(model.selectedBundle == nil)

            Button("Delete Machine…", role: .destructive) {
                guard let bundle = model.selectedBundle else { return }
                model.delete(bundle)
            }
            .disabled(model.selectedBundle == nil)
        }
    }
}

/// Settings window: host capabilities and library location.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("Host") {
                LabeledContent("Virtualization supported", value: VZVirtualMachine.isSupported ? "Yes" : "No")
                LabeledContent("Rosetta for Linux", value: RosettaSupport.description)
                LabeledContent("Bridgeable interfaces", value: "\(VZBridgedNetworkInterface.networkInterfaces.count)")
                LabeledContent("Maximum vCPUs", value: "\(VZVirtualMachineConfiguration.maximumAllowedCPUCount)")
                LabeledContent("Maximum memory", value: ByteCountFormatter.string(
                    fromByteCount: Int64(VZVirtualMachineConfiguration.maximumAllowedMemorySize), countStyle: .memory))
            }
            Section("Library") {
                LabeledContent("Machines folder") {
                    Text(model.libraryPath)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding()
    }
}
