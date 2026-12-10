import SwiftUI
import SiliconVirtKit

enum MachineTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case console = "Console"
    case hardware = "Hardware"
    case serial = "Serial"
    case snapshots = "Snapshots"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .console: "display"
        case .hardware: "cpu"
        case .serial: "text.alignleft"
        case .snapshots: "clock.arrow.circlepath"
        }
    }
}

struct MachineDetailView: View {
    let session: VirtualMachineSession
    @State private var tab: MachineTab = .overview

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $tab) {
                ForEach(MachineTab.allCases) { item in
                    Label(item.rawValue, systemImage: item.symbol).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal)
            .padding(.vertical, 10)

            Divider()

            if let error = session.lastError {
                ErrorBanner(message: error) { session.clearError() }
            }

            Group {
                switch tab {
                case .overview: OverviewView(session: session)
                case .console: ConsoleView(session: session)
                case .hardware: HardwareEditorView(session: session)
                case .serial: SerialConsoleView(session: session)
                case .snapshots: SnapshotsView(session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(session.configuration.name)
        .navigationSubtitle(session.state.label)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if session.canStart {
                    Button { Task { await session.start() } } label: {
                        Label("Start", systemImage: "play.fill")
                    }
                    .help("Start the machine (⌘R)")
                    .disabled(session.isBusy)
                }
                if session.canPause {
                    Button { Task { await session.pause() } } label: {
                        Label("Pause", systemImage: "pause.fill")
                    }
                    .help("Pause the machine (⌘⇧P)")
                }
                if session.canResume {
                    Button { Task { await session.resume() } } label: {
                        Label("Resume", systemImage: "playpause.fill")
                    }
                    .help("Resume the machine (⌘⇧P)")
                }
                if session.canStop {
                    Button { session.requestShutdown() } label: {
                        Label("Shut Down", systemImage: "power")
                    }
                    .help("Ask the guest to shut down (⌘.)")
                    Button { Task { await session.forceStop() } } label: {
                        Label("Force Stop", systemImage: "stop.fill")
                    }
                    .help("Power off immediately (⌘⌥.)")
                }
            }
        }
    }
}

struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .font(.callout)
                .textSelection(.enabled)
            Spacer()
            Button("Dismiss", action: dismiss)
                .buttonStyle(.borderless)
        }
        .padding(12)
        .background(.yellow.opacity(0.12))
    }
}

struct OverviewView: View {
    let session: VirtualMachineSession

    private var config: VMConfiguration { session.configuration }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if session.state == .installing {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Installing macOS")
                            .font(.headline)
                        ProgressView(value: session.installProgress)
                        Text("Keep this window open. The machine restarts a few times during installation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 14)], spacing: 14) {
                    StatCard(title: "Guest", value: config.guest.displayName, symbol: config.guest == .macOS ? "apple.logo" : "terminal")
                    StatCard(title: "vCPUs", value: "\(config.cpuCount)", symbol: "cpu")
                    StatCard(title: "Memory", value: "\(config.memoryMiB / 1024) GiB", symbol: "memorychip")
                    StatCard(title: "Disks", value: "\(config.storage.count)", symbol: "internaldrive")
                    StatCard(title: "Network", value: "\(config.network.count) device(s)", symbol: "network")
                    StatCard(title: "Shared folders", value: "\(config.sharedFolders.count)", symbol: "folder")
                    StatCard(title: "Boot", value: config.boot.displayName, symbol: "power")
                    StatCard(title: "Serial ports", value: "\(config.serialPorts.count)", symbol: "text.alignleft")
                }

                GroupBox("Bundle") {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("Location") {
                            Text(session.bundle.url.path)
                                .textSelection(.enabled)
                                .font(.caption.monospaced())
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        LabeledContent("Created") {
                            Text(config.createdAt, format: .dateTime.year().month().day().hour().minute())
                        }
                        LabeledContent("Identifier") {
                            Text(config.id.uuidString).font(.caption.monospaced()).textSelection(.enabled)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !config.notes.isEmpty {
                    GroupBox("Notes") {
                        Text(config.notes)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(24)
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
            Text(value)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}
