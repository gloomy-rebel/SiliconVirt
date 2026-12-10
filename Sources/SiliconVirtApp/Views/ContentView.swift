import SwiftUI
import SiliconVirtKit

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 250)
        } detail: {
            if let bundle = model.selectedBundle, let session = model.session(for: bundle) {
                MachineDetailView(session: session)
            } else {
                WelcomeView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.showingNewMachine = true
                } label: {
                    Label("New Machine", systemImage: "plus")
                }
                .help("Create a Linux or macOS virtual machine (⌘N)")
            }
        }
        .sheet(isPresented: $model.showingNewMachine) {
            NewMachineSheet()
                .environment(model)
        }
        .sheet(item: $model.renaming) { bundle in
            RenameMachineSheet(bundle: bundle)
                .environment(model)
        }
        .confirmationDialog(
            "Move “\(model.confirmingDelete?.name ?? "")” to the Trash?",
            isPresented: Binding(get: { model.confirmingDelete != nil }, set: { if !$0 { model.confirmingDelete = nil } }),
            titleVisibility: .visible,
            presenting: model.confirmingDelete
        ) { bundle in
            Button("Move to Trash", role: .destructive) { model.delete(bundle) }
        } message: { _ in
            Text("The machine's folder, including its disks and snapshots, moves to the Trash. You can restore it from there.")
        }
        .alert("SiliconVirt", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .overlay {
            if let creation = model.creation {
                CreationOverlay(status: creation)
            }
        }
    }
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List(selection: $model.selection) {
            Section("Machines") {
                ForEach(model.bundles) { bundle in
                    if let session = model.session(for: bundle) {
                        MachineRow(session: session)
                            .tag(bundle.id)
                            .contextMenu {
                                MachineContextMenu(bundle: bundle, session: session)
                            }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if model.bundles.isEmpty {
                ContentUnavailableView {
                    Label("No Machines", systemImage: "desktopcomputer")
                } description: {
                    Text("Create a Linux or macOS machine to get started.")
                } actions: {
                    Button("New Machine") { model.showingNewMachine = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("SiliconVirt")
    }
}

struct MachineRow: View {
    let session: VirtualMachineSession

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: session.configuration.guest == .macOS ? "apple.logo" : "terminal")
                .frame(width: 22)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.configuration.name)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    StatusDot(state: session.state)
                    Text(session.state.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct StatusDot: View {
    let state: MachineState

    var body: some View {
        Circle()
            .fill(state.tint)
            .frame(width: 7, height: 7)
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("SiliconVirt", systemImage: "cpu")
        } description: {
            Text("Select a machine in the sidebar, or create a new Linux or macOS virtual machine on Apple silicon.")
        } actions: {
            Button("New Machine") { model.showingNewMachine = true }
                .buttonStyle(.borderedProminent)
        }
    }
}

struct CreationOverlay: View {
    let status: CreationStatus

    var body: some View {
        VStack(spacing: 14) {
            if let fraction = status.fraction, fraction > 0 {
                ProgressView(value: fraction)
                    .frame(width: 260)
            } else {
                ProgressView()
            }
            Text(status.title)
                .font(.headline)
        }
        .padding(28)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 12)
    }
}

extension MachineState {
    var label: String {
        switch self {
        case .stopped: "Stopped"
        case .starting: "Starting"
        case .running: "Running"
        case .paused: "Paused"
        case .stopping: "Shutting down"
        case .saving: "Saving state"
        case .restoring: "Restoring state"
        case .installing: "Installing macOS"
        }
    }

    var tint: Color {
        switch self {
        case .running: .green
        case .paused: .yellow
        case .starting, .stopping, .saving, .restoring, .installing: .orange
        case .stopped: .secondary
        }
    }
}
