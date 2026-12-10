import SwiftUI
import SiliconVirtKit

// MARK: - Snapshots

struct SnapshotsView: View {
    let session: VirtualMachineSession
    @State private var name = ""
    @State private var pendingRestore: Snapshot?
    @State private var pendingDelete: Snapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox("Take a Snapshot") {
                HStack {
                    TextField("Name, such as “Before upgrade”", text: $name)
                        .textFieldStyle(.roundedBorder)
                    Button("Save State") {
                        let label = name
                        name = ""
                        Task { await session.takeSnapshot(named: label) }
                    }
                    .disabled(!(session.canPause || session.canResume) || session.state == .saving)
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 4)
                Text("Saving pauses a running machine, writes its memory and devices to a file, then resumes it. Restoring starts from that exact moment.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            List {
                ForEach(session.snapshots) { snapshot in
                    HStack {
                        Image(systemName: "clock.arrow.circlepath").foregroundStyle(.tint)
                        VStack(alignment: .leading) {
                            Text(snapshot.name)
                            Text("\(snapshot.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(ByteCountFormatter.string(fromByteCount: Int64(snapshot.sizeBytes), countStyle: .file))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Restore") { pendingRestore = snapshot }
                            .disabled(!session.canStart)
                            .help(session.canStart ? "Start from this snapshot" : "Stop the machine before restoring")
                        Button(role: .destructive) { pendingDelete = snapshot } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 2)
                }
            }
            .overlay {
                if session.snapshots.isEmpty {
                    ContentUnavailableView("No snapshots", systemImage: "clock.arrow.circlepath",
                                           description: Text("Snapshots appear here after you save a machine state."))
                }
            }
        }
        .padding(20)
        .confirmationDialog("Restore “\(pendingRestore?.name ?? "")”?",
                            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .visible) {
            Button("Restore and Resume") {
                if let snapshot = pendingRestore {
                    Task { await session.restoreSnapshot(snapshot) }
                }
            }
        } message: {
            Text("The machine resumes exactly where the snapshot was taken. Unsaved work since then is lost.")
        }
        .confirmationDialog("Delete “\(pendingDelete?.name ?? "")”?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Snapshot", role: .destructive) {
                if let snapshot = pendingDelete {
                    session.deleteSnapshot(snapshot)
                }
            }
        } message: {
            Text("The saved state file is removed. This cannot be undone.")
        }
    }
}

// MARK: - Serial

struct SerialConsoleView: View {
    let session: VirtualMachineSession
    @State private var selectedPort: UUID?
    @State private var input = ""

    private var ports: [SerialPort] { session.configuration.serialPorts }

    private var port: SerialPort? {
        ports.first { $0.id == selectedPort } ?? ports.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if ports.isEmpty {
                ContentUnavailableView("No serial ports", systemImage: "text.alignleft",
                                       description: Text("Add a serial port in the Hardware tab."))
            } else if let port {
                HStack {
                    Picker("Port", selection: Binding(get: { port.id }, set: { selectedPort = $0 })) {
                        ForEach(ports) { Text($0.name).tag($0.id) }
                    }
                    .frame(maxWidth: 240)
                    Text(attachmentLabel(port.attachment))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear") { session.clearSerialTranscript(for: port) }
                }
                .padding(12)

                Divider()

                ScrollViewReader { proxy in
                    ScrollView {
                        Text(transcript(for: port))
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(12)
                            .id("bottom")
                    }
                    .background(Color(nsColor: .textBackgroundColor))
                    .onChange(of: session.serialTranscripts[port.id] ?? "") {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }

                HStack {
                    TextField("Send text to the guest and press Return", text: $input)
                        .font(.body.monospaced())
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { send(to: port) }
                        .disabled(port.attachment != .hostPipe)
                    Button("Send") { send(to: port) }
                        .disabled(port.attachment != .hostPipe || input.isEmpty)
                }
                .padding(12)

                if port.attachment != .hostPipe {
                    Text("Set this port's output to “Live console” in the Hardware tab to type into it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 10)
                }
            }
        }
    }

    private func transcript(for port: SerialPort) -> String {
        if port.attachment == .none {
            return "This port is disconnected."
        }
        if port.attachment == .logFile {
            let url = session.bundle.serialLogURL(for: port)
            return (try? String(contentsOf: url, encoding: .utf8)) ?? "No log yet. Start the machine to record output."
        }
        let text = session.serialTranscripts[port.id] ?? ""
        return text.isEmpty ? "Waiting for output…" : text
    }

    private func send(to port: SerialPort) {
        guard !input.isEmpty else { return }
        session.sendSerial(input + "\n", to: port)
        input = ""
    }

    private func attachmentLabel(_ attachment: SerialAttachment) -> String {
        switch attachment {
        case .none: "Disconnected"
        case .logFile: "Logging to the bundle"
        case .hostPipe: "Live console"
        }
    }
}
