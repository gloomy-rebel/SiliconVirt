import SwiftUI
import SiliconVirtKit
import Virtualization

// MARK: - Network

/// The kinds of network attachment shown in the picker. Associated values are edited in place.
enum NetworkKind: String, CaseIterable, Identifiable {
    case nat = "NAT"
    case bridged = "Bridged"
    case unixDatagram = "Unix datagram socket"
    case vmnetShared = "vmnet shared"
    case vmnetHost = "vmnet host-only"

    var id: String { rawValue }

    init(_ attachment: NetworkAttachment) {
        switch attachment {
        case .nat: self = .nat
        case .bridged: self = .bridged
        case .unixDatagram: self = .unixDatagram
        case .vmnetShared: self = .vmnetShared
        case .vmnetHost: self = .vmnetHost
        }
    }

    var defaultAttachment: NetworkAttachment {
        switch self {
        case .nat: .nat
        case .bridged: .bridged(interfaceIdentifier: VZBridgedNetworkInterface.networkInterfaces.first?.identifier ?? "")
        case .unixDatagram: .unixDatagram(peerSocketPath: "", maximumTransmissionUnit: 1500)
        case .vmnetShared: .vmnetShared
        case .vmnetHost: .vmnetHost
        }
    }
}

struct NetworkSection: View {
    let session: VirtualMachineSession

    var body: some View {
        Section {
            if session.configuration.network.isEmpty {
                Text("No network device. The guest will be offline.")
                    .foregroundStyle(.secondary)
            }
            ForEach(session.configuration.network.indices, id: \.self) { index in
                NetworkRow(session: session, index: index)
            }
            Button {
                session.edit {
                    let number = $0.network.count + 1
                    $0.network.append(NetworkDevice(label: "Network \(number)", attachment: .nat,
                                                    macAddress: VZMACAddress.randomLocallyAdministered().string))
                }
            } label: {
                Label("Add Network Device", systemImage: "plus.circle")
            }
        } header: {
            Text("Network")
        } footer: {
            Text("NAT needs no setup. Bridged, vmnet, and socket networks may need extra entitlements or a running peer.")
        }
    }
}

struct NetworkRow: View {
    let session: VirtualMachineSession
    let index: Int

    private var device: NetworkDevice { session.configuration.network[index] }

    private func update(_ change: @escaping (inout NetworkDevice) -> Void) {
        session.edit { config in
            guard config.network.indices.contains(index) else { return }
            change(&config.network[index])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "network").foregroundStyle(.tint).frame(width: 22)
                TextField("Label", text: Binding(get: { device.label }, set: { value in update { $0.label = value } }))
                    .frame(maxWidth: 180)
                Picker("Attachment", selection: Binding(
                    get: { NetworkKind(device.attachment) },
                    set: { kind in update { $0.attachment = kind.defaultAttachment } }
                )) {
                    ForEach(NetworkKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .frame(maxWidth: 260)
                Spacer()
                Button(role: .destructive) {
                    session.edit { $0.network.remove(at: index) }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }

            attachmentDetails
                .font(.callout)

            HStack {
                Text("MAC").font(.callout).foregroundStyle(.secondary)
                TextField("Automatic", text: Binding(
                    get: { device.macAddress ?? "" },
                    set: { value in update { $0.macAddress = value.isEmpty ? nil : value } }
                ))
                .font(.body.monospaced())
                .frame(maxWidth: 200)
                Button("Generate") {
                    update { $0.macAddress = VZMACAddress.randomLocallyAdministered().string }
                }
                .buttonStyle(.borderless)
                Button("Automatic") {
                    update { $0.macAddress = nil }
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var attachmentDetails: some View {
        switch device.attachment {
        case .nat, .vmnetShared, .vmnetHost:
            EmptyView()

        case .bridged(let identifier):
            let interfaces = VZBridgedNetworkInterface.networkInterfaces
            if interfaces.isEmpty {
                Text("No bridgeable host interfaces are available.").foregroundStyle(.secondary)
            } else {
                Picker("Host interface", selection: Binding(
                    get: { identifier },
                    set: { value in update { $0.attachment = .bridged(interfaceIdentifier: value) } }
                )) {
                    ForEach(interfaces, id: \.identifier) { interface in
                        Text(interface.localizedDisplayName ?? interface.identifier).tag(interface.identifier)
                    }
                }
            }

        case .unixDatagram(let path, let mtu):
            HStack {
                TextField("Peer socket path", text: Binding(
                    get: { path },
                    set: { value in update { $0.attachment = .unixDatagram(peerSocketPath: value, maximumTransmissionUnit: mtu) } }
                ))
                .font(.body.monospaced())
                Stepper("MTU \(mtu)", value: Binding(
                    get: { mtu },
                    set: { value in update { $0.attachment = .unixDatagram(peerSocketPath: path, maximumTransmissionUnit: value) } }
                ), in: 576...65535, step: 100)
                .frame(maxWidth: 200)
            }
        }
    }
}

// MARK: - Shared folders

struct SharedFoldersSection: View {
    let session: VirtualMachineSession
    @State private var rosettaMessage: String?
    @State private var installingRosetta = false

    var body: some View {
        Section {
            ForEach(session.configuration.sharedFolders.indices, id: \.self) { index in
                ShareDeviceRow(session: session, index: index, rosettaMessage: $rosettaMessage, installingRosetta: $installingRosetta)
            }
            Menu {
                Button("Folder Share (VirtIO-FS)") { addShare(.single) }
                Button("Multiple Folders") { addShare(.multiple) }
                if session.configuration.guest == .linux {
                    Button("Rosetta for Linux") { addShare(.rosetta) }
                }
            } label: {
                Label("Add Shared Folder Device", systemImage: "plus.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            if let rosettaMessage {
                Text(rosettaMessage).font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text("Shared Folders")
        } footer: {
            Text("Guests mount folders by tag. Linux: mount -t virtiofs TAG /mnt. macOS guests see a folder named after the tag in /Volumes/My Shared Files.")
        }
    }

    private func addShare(_ mode: SharedFolderMode) {
        let count = session.configuration.sharedFolders.count + 1
        session.edit {
            let tag = mode == .rosetta ? "rosetta" : "share\(count)"
            $0.sharedFolders.append(SharedFolderDevice(tag: tag, mode: mode))
        }
    }
}

struct ShareDeviceRow: View {
    let session: VirtualMachineSession
    let index: Int
    @Binding var rosettaMessage: String?
    @Binding var installingRosetta: Bool

    private var device: SharedFolderDevice { session.configuration.sharedFolders[index] }

    private func update(_ change: @escaping (inout SharedFolderDevice) -> Void) {
        session.edit { config in
            guard config.sharedFolders.indices.contains(index) else { return }
            change(&config.sharedFolders[index])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: device.mode == .rosetta ? "figure.run" : "folder")
                    .foregroundStyle(.tint)
                    .frame(width: 22)
                TextField("Tag", text: Binding(get: { device.tag }, set: { value in update { $0.tag = value } }))
                    .font(.body.monospaced())
                    .frame(maxWidth: 200)
                Picker("Mode", selection: Binding(get: { device.mode }, set: { value in update { $0.mode = value } })) {
                    Text("Single folder").tag(SharedFolderMode.single)
                    Text("Multiple folders").tag(SharedFolderMode.multiple)
                    Text("Rosetta").tag(SharedFolderMode.rosetta)
                }
                .frame(maxWidth: 260)
                Spacer()
                Button(role: .destructive) {
                    session.edit { $0.sharedFolders.remove(at: index) }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }

            if device.mode == .rosetta {
                rosettaStatus
            } else {
                ForEach(device.folders.indices, id: \.self) { folderIndex in
                    folderRow(folderIndex)
                }
                Button("Add Folder") {
                    update {
                        $0.folders.append(SharedFolder(name: "folder\($0.folders.count + 1)",
                                                       reference: FileReference(path: "")))
                    }
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }

    private func folderRow(_ folderIndex: Int) -> some View {
        let folder = device.folders[folderIndex]
        return HStack(alignment: .center) {
            if device.mode == .multiple {
                TextField("Name", text: Binding(
                    get: { folder.name },
                    set: { value in update { $0.folders[folderIndex].name = value } }
                ))
                .frame(maxWidth: 140)
            }
            FileChooserField(
                title: device.mode == .multiple ? "Folder" : "Host folder",
                reference: Binding(
                    get: { folder.reference.path.isEmpty ? nil : folder.reference },
                    set: { value in update { $0.folders[folderIndex].reference = value ?? FileReference(path: "") } }
                ),
                contentTypes: [.folder],
                placeholder: "Choose a folder"
            )
            Toggle("Read-only", isOn: Binding(
                get: { folder.readOnly },
                set: { value in update { $0.folders[folderIndex].readOnly = value } }
            ))
            .toggleStyle(.checkbox)
            Button(role: .destructive) {
                update { $0.folders.remove(at: folderIndex) }
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder
    private var rosettaStatus: some View {
        HStack {
            Text("Rosetta: \(RosettaSupport.description)")
                .foregroundStyle(.secondary)
            if RosettaSupport.availability == .notInstalled {
                Button(installingRosetta ? "Installing…" : "Install Rosetta") {
                    installingRosetta = true
                    Task {
                        do {
                            try await RosettaSupport.install()
                            rosettaMessage = "Rosetta installed."
                        } catch {
                            rosettaMessage = error.localizedDescription
                        }
                        installingRosetta = false
                    }
                }
                .disabled(installingRosetta)
            }
        }
        .font(.callout)
    }
}
