import SwiftUI
import UniformTypeIdentifiers
import SiliconVirtKit
import Virtualization

struct StorageSection: View {
    let session: VirtualMachineSession

    @State private var importKind: ImportKind?
    @State private var showingNewDisk = false
    @State private var showingNetworkBlock = false
    @State private var failure: String?

    enum ImportKind: Identifiable {
        case existingImage, installerISO, blockDevice
        var id: Self { self }

        var title: String {
            switch self {
            case .existingImage: "Choose a disk image"
            case .installerISO: "Choose an installer ISO"
            case .blockDevice: "Choose a block device or raw file"
            }
        }
    }

    var body: some View {
        Section {
            if session.configuration.storage.isEmpty {
                Text("No storage. Add a disk or an installer image.")
                    .foregroundStyle(.secondary)
            }
            ForEach(session.configuration.storage.indices, id: \.self) { index in
                StorageRow(session: session, index: index)
            }
            Menu {
                Button("New Disk Image…") { showingNewDisk = true }
                Button("Existing Disk Image…") { importKind = .existingImage }
                Button("Installer ISO…") { importKind = .installerISO }
                Button("Block Device or Raw File…") { importKind = .blockDevice }
                Button("Network Block Device…") { showingNetworkBlock = true }
            } label: {
                Label("Add Storage", systemImage: "plus.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        } header: {
            Text("Storage")
        } footer: {
            Text("Removing a device keeps any disk image file in the bundle's disks folder.")
        }
        .fileImporter(
            isPresented: Binding(get: { importKind != nil }, set: { if !$0 { importKind = nil } }),
            allowedContentTypes: importKind == .installerISO ? [UTType(filenameExtension: "iso") ?? .data] : [.data, .item]
        ) { result in
            guard let kind = importKind else { return }
            importKind = nil
            do {
                let url = try result.get()
                let reference = try BookmarkResolver.makeReference(for: url)
                addDevice(for: kind, reference: reference)
            } catch {
                failure = error.localizedDescription
            }
        }
        .sheet(isPresented: $showingNewDisk) {
            NewDiskSheet(session: session)
        }
        .sheet(isPresented: $showingNetworkBlock) {
            NetworkBlockSheet(session: session)
        }
        .alert("Could not add storage", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func addDevice(for kind: ImportKind, reference: FileReference) {
        let device: StorageDevice
        switch kind {
        case .existingImage:
            device = StorageDevice(label: reference.displayName, interface: .virtioBlock,
                                   backing: .externalImage(reference, readOnly: false, caching: .automatic, sync: .full))
        case .installerISO:
            device = StorageDevice(label: reference.displayName, interface: .usbMassStorage,
                                   backing: .externalImage(reference, readOnly: true, caching: .cached, sync: .full))
        case .blockDevice:
            device = StorageDevice(label: reference.displayName, interface: .virtioBlock,
                                   backing: .blockDevice(reference, readOnly: false, sync: .full))
        }
        session.edit { $0.storage.append(device) }
    }
}

struct StorageRow: View {
    let session: VirtualMachineSession
    let index: Int

    private var device: StorageDevice { session.configuration.storage[index] }

    private func update(_ change: @escaping (inout StorageDevice) -> Void) {
        session.edit { config in
            guard config.storage.indices.contains(index) else { return }
            change(&config.storage[index])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(.tint)
                    .frame(width: 22)
                TextField("Label", text: Binding(get: { device.label }, set: { value in update { $0.label = value } }))
                    .frame(maxWidth: 200)
                Picker("Interface", selection: Binding(get: { device.interface }, set: { value in update { $0.interface = value } })) {
                    ForEach(availableInterfaces, id: \.self) { Text($0.displayName).tag($0) }
                }
                .frame(maxWidth: 220)
                Spacer()
                Button(role: .destructive) {
                    session.edit { $0.storage.remove(at: index) }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove this storage device")
            }
            Text(summary)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: 16) {
                if device.backing.supportsReadOnlyToggle {
                    Toggle("Read-only", isOn: Binding(get: { device.backing.isReadOnly }, set: { value in
                        update { $0.backing = $0.backing.settingReadOnly(value) }
                    }))
                }
                if let caching = device.backing.caching {
                    Picker("Caching", selection: Binding(get: { caching }, set: { value in
                        update { $0.backing = $0.backing.settingCaching(value) }
                    })) {
                        ForEach(DiskCachingMode.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    .frame(maxWidth: 240)
                }
                if let sync = device.backing.sync {
                    Picker("Sync", selection: Binding(get: { sync }, set: { value in
                        update { $0.backing = $0.backing.settingSync(value) }
                    })) {
                        ForEach(DiskSynchronizationMode.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    .frame(maxWidth: 200)
                }
            }
            .font(.callout)
        }
        .padding(.vertical, 4)
    }

    private var availableInterfaces: [StorageInterface] {
        switch device.backing {
        case .externalImage where device.interface == .usbMassStorage:
            [.usbMassStorage, .virtioBlock, .nvme]
        default:
            [.virtioBlock, .nvme, .usbMassStorage]
        }
    }

    private var icon: String {
        switch device.backing {
        case .externalImage: "opticaldisc"
        case .diskImage: "internaldrive"
        case .blockDevice: "externaldrive"
        case .networkBlock: "network"
        }
    }

    private var summary: String {
        switch device.backing {
        case .diskImage(let path, _, _, _):
            let size = DiskImage.logicalSize(of: session.bundle.diskURL(relativePath: path))
                .map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? "missing"
            return "Disk image · disks/\(path) · \(size)"
        case .externalImage(let reference, _, _, _):
            return "Image · \(reference.path)"
        case .blockDevice(let reference, _, _):
            return "Block device · \(reference.path)"
        case .networkBlock(let url, _, _, _):
            return "Network block · \(url.absoluteString)"
        }
    }
}

extension StorageBacking {
    var supportsReadOnlyToggle: Bool {
        if case .networkBlock = self { return false }
        return true
    }

    var caching: DiskCachingMode? {
        switch self {
        case .diskImage(_, _, let caching, _), .externalImage(_, _, let caching, _): caching
        default: nil
        }
    }

    var sync: DiskSynchronizationMode? {
        switch self {
        case .diskImage(_, _, _, let sync), .externalImage(_, _, _, let sync),
             .blockDevice(_, _, let sync), .networkBlock(_, _, _, let sync):
            sync
        }
    }

    func settingReadOnly(_ value: Bool) -> StorageBacking {
        switch self {
        case .diskImage(let path, _, let caching, let sync): .diskImage(relativePath: path, readOnly: value, caching: caching, sync: sync)
        case .externalImage(let ref, _, let caching, let sync): .externalImage(ref, readOnly: value, caching: caching, sync: sync)
        case .blockDevice(let ref, _, let sync): .blockDevice(ref, readOnly: value, sync: sync)
        case .networkBlock(let url, let timeout, _, let sync): .networkBlock(url: url, timeoutSeconds: timeout, readOnly: value, sync: sync)
        }
    }

    func settingCaching(_ value: DiskCachingMode) -> StorageBacking {
        switch self {
        case .diskImage(let path, let ro, _, let sync): .diskImage(relativePath: path, readOnly: ro, caching: value, sync: sync)
        case .externalImage(let ref, let ro, _, let sync): .externalImage(ref, readOnly: ro, caching: value, sync: sync)
        default: self
        }
    }

    func settingSync(_ value: DiskSynchronizationMode) -> StorageBacking {
        switch self {
        case .diskImage(let path, let ro, let caching, _): .diskImage(relativePath: path, readOnly: ro, caching: caching, sync: value)
        case .externalImage(let ref, let ro, let caching, _): .externalImage(ref, readOnly: ro, caching: caching, sync: value)
        case .blockDevice(let ref, let ro, _): .blockDevice(ref, readOnly: ro, sync: value)
        case .networkBlock(let url, let timeout, let ro, _): .networkBlock(url: url, timeoutSeconds: timeout, readOnly: ro, sync: value)
        }
    }
}

// MARK: - Sheets

struct NewDiskSheet: View {
    let session: VirtualMachineSession
    @Environment(\.dismiss) private var dismiss

    @State private var gibibytes = 64
    @State private var interface: StorageInterface = .virtioBlock
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Disk Image").font(.title2.bold())
            Form {
                Stepper(value: $gibibytes, in: 1...4096, step: 8) {
                    LabeledContent("Size", value: "\(gibibytes) GiB (sparse)")
                }
                Picker("Interface", selection: $interface) {
                    ForEach([StorageInterface.virtioBlock, .nvme]) { Text($0.displayName).tag($0) }
                }
            }
            .formStyle(.grouped)
            if let failure {
                Text(failure).foregroundStyle(.red).font(.caption)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Create") { create() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func create() {
        let relative = "disk-\(UUID().uuidString.prefix(8)).img"
        do {
            try DiskImage.createSparseRaw(at: session.bundle.diskURL(relativePath: relative), gibibytes: gibibytes)
            session.edit {
                $0.storage.append(StorageDevice(
                    label: "Disk \($0.storage.count + 1)",
                    interface: interface,
                    backing: .diskImage(relativePath: relative, readOnly: false, caching: .automatic, sync: .full)
                ))
            }
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}

struct NetworkBlockSheet: View {
    let session: VirtualMachineSession
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = "nbd://192.168.1.10:10809"
    @State private var timeout = 30.0
    @State private var readOnly = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Network Block Device").font(.title2.bold())
            Text("Serve a disk over NBD or another URL supported by the framework.")
                .foregroundStyle(.secondary)
            Form {
                TextField("URL", text: $urlText)
                    .font(.body.monospaced())
                LabeledContent("Timeout") {
                    HStack {
                        TextField("Seconds", value: $timeout, format: .number).frame(width: 70)
                        Text("seconds")
                    }
                }
                Toggle("Read-only", isOn: $readOnly)
            }
            .formStyle(.grouped)
            if let failure {
                Text(failure).foregroundStyle(.red).font(.caption)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    private func add() {
        guard let url = URL(string: urlText), url.scheme != nil else {
            failure = "Enter a full URL, such as nbd://host:10809."
            return
        }
        do {
            try VZNetworkBlockDeviceStorageDeviceAttachment.validate(url)
        } catch {
            failure = error.localizedDescription
            return
        }
        session.edit {
            $0.storage.append(StorageDevice(
                label: url.host ?? "Network disk",
                interface: .virtioBlock,
                backing: .networkBlock(url: url, timeoutSeconds: timeout, readOnly: readOnly, sync: .full)
            ))
        }
        dismiss()
    }
}
