import AppKit
import SwiftUI
import SiliconVirtKit
import Virtualization

/// Shows the framework's display for a running machine. Keyboard and pointer input go to the guest.
struct ConsoleView: View {
    let session: VirtualMachineSession
    @State private var capturesSystemKeys = true

    var body: some View {
        ZStack {
            Color.black
            if let machine = session.machine, session.state == .running || session.state == .paused {
                VirtualMachineDisplay(machine: machine, capturesSystemKeys: capturesSystemKeys)
                    .overlay(alignment: .topTrailing) {
                        if session.state == .paused {
                            Label("Paused", systemImage: "pause.circle.fill")
                                .padding(10)
                                .background(.regularMaterial, in: Capsule())
                                .padding()
                        }
                    }
            } else {
                ContentUnavailableView {
                    Label("Machine is off", systemImage: "display")
                        .foregroundStyle(.white)
                } description: {
                    Text(session.state.label)
                        .foregroundStyle(.white.opacity(0.7))
                } actions: {
                    if session.canStart {
                        Button("Start Machine") { Task { await session.start() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Toggle(isOn: $capturesSystemKeys) {
                    Label("Capture System Keys", systemImage: "keyboard")
                }
                .help("Send ⌘-Tab and other system shortcuts to the guest while the console is focused")
            }
        }
    }
}

struct VirtualMachineDisplay: NSViewRepresentable {
    let machine: VZVirtualMachine
    let capturesSystemKeys: Bool

    func makeNSView(context: Context) -> VZVirtualMachineView {
        let view = VZVirtualMachineView()
        view.virtualMachine = machine
        view.automaticallyReconfiguresDisplay = true
        view.capturesSystemKeys = capturesSystemKeys
        return view
    }

    func updateNSView(_ view: VZVirtualMachineView, context: Context) {
        if view.virtualMachine !== machine {
            view.virtualMachine = machine
        }
        view.capturesSystemKeys = capturesSystemKeys
    }
}
