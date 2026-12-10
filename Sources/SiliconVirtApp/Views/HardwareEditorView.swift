import SwiftUI
import SiliconVirtKit
import Virtualization

/// The hardware editor. Every change is saved to `vm.json`; the form is read-only while the machine runs.
struct HardwareEditorView: View {
    let session: VirtualMachineSession

    var body: some View {
        Form {
            if !session.isEditable {
                Section {
                    Label("Stop the machine to change its hardware.", systemImage: "lock.fill")
                        .foregroundStyle(.secondary)
                }
            }

            Group {
                CPUMemorySection(session: session)
                BootSection(session: session)
                StorageSection(session: session)
                NetworkSection(session: session)
                SharedFoldersSection(session: session)
                GraphicsSection(session: session)
                InputAudioSection(session: session)
                DevicesSection(session: session)
            }
            .disabled(!session.isEditable)
        }
        .formStyle(.grouped)
    }
}

// MARK: - CPU and memory

struct CPUMemorySection: View {
    let session: VirtualMachineSession

    private var cpuRange: ClosedRange<Int> {
        let minimum = VZVirtualMachineConfiguration.minimumAllowedCPUCount
        let maximum = max(minimum, VZVirtualMachineConfiguration.maximumAllowedCPUCount)
        return minimum...maximum
    }

    private var memoryRange: ClosedRange<Int> {
        let minimum = max(1, Int(VZVirtualMachineConfiguration.minimumAllowedMemorySize / (1024 * 1024 * 1024)))
        let maximum = max(minimum, Int(VZVirtualMachineConfiguration.maximumAllowedMemorySize / (1024 * 1024 * 1024)))
        return minimum...maximum
    }

    var body: some View {
        Section {
            Stepper(value: session.binding(\.cpuCount), in: cpuRange) {
                LabeledContent("Virtual CPUs", value: "\(session.configuration.cpuCount)")
            }
            Stepper(value: Binding(
                get: { Int(session.configuration.memoryMiB / 1024) },
                set: { gib in session.edit { $0.memoryMiB = UInt64(gib) * 1024 } }
            ), in: memoryRange) {
                LabeledContent("Memory", value: "\(session.configuration.memoryMiB / 1024) GiB")
            }
            Text("Framework limits on this host: \(cpuRange.lowerBound)–\(cpuRange.upperBound) CPUs, \(memoryRange.lowerBound)–\(memoryRange.upperBound) GiB.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("CPU and Memory")
        }
    }
}

// MARK: - Boot

struct BootSection: View {
    let session: VirtualMachineSession

    var body: some View {
        Section("Boot") {
            switch session.configuration.boot {
            case .macOS:
                LabeledContent("Boot loader", value: "macOS (framework managed)")
            case .efi:
                LabeledContent("Boot loader", value: "UEFI with variable store")
                Button("Use Linux kernel boot instead") {
                    session.edit {
                        $0.boot = .linuxKernel(
                            kernel: FileReference(path: ""),
                            initramfs: nil,
                            commandLine: "console=hvc0"
                        )
                    }
                }
            case .linuxKernel(let kernel, let initramfs, let commandLine):
                FileChooserField(title: "Kernel", reference: Binding(
                    get: { kernel.path.isEmpty ? nil : kernel },
                    set: { newValue in
                        session.edit { $0.boot = .linuxKernel(kernel: newValue ?? FileReference(path: ""), initramfs: initramfs, commandLine: commandLine) }
                    }
                ), contentTypes: [.data, .item])
                FileChooserField(title: "Initial ramdisk", reference: Binding(
                    get: { initramfs },
                    set: { newValue in
                        session.edit { $0.boot = .linuxKernel(kernel: kernel, initramfs: newValue, commandLine: commandLine) }
                    }
                ), contentTypes: [.data, .item], placeholder: "None")
                TextField("Kernel command line", text: Binding(
                    get: { commandLine },
                    set: { newValue in
                        session.edit { $0.boot = .linuxKernel(kernel: kernel, initramfs: initramfs, commandLine: newValue) }
                    }
                ))
                .font(.body.monospaced())
                Button("Use UEFI boot instead") {
                    session.edit { $0.boot = .efi }
                    try? MachineProvisioner.provisionLinux(configuration: session.configuration, bundle: session.bundle)
                }
            }
        }
    }
}

// MARK: - Graphics

struct GraphicsSection: View {
    let session: VirtualMachineSession

    private enum Kind: String, CaseIterable, Identifiable {
        case none = "None"
        case virtio = "VirtIO GPU"
        case mac = "Mac displays"
        var id: String { rawValue }
    }

    private var kind: Kind {
        switch session.configuration.graphics {
        case .none: .none
        case .virtio: .virtio
        case .macDisplays: .mac
        }
    }

    var body: some View {
        Section("Graphics") {
            Picker("Device", selection: Binding(
                get: { kind },
                set: { newKind in
                    session.edit {
                        switch newKind {
                        case .none: $0.graphics = .none
                        case .virtio: $0.graphics = .virtio(scanouts: [DisplaySize(width: 1280, height: 800)])
                        case .mac: $0.graphics = .macDisplays([MacDisplay(width: 1920, height: 1200, pixelsPerInch: 144)])
                        }
                    }
                }
            )) {
                ForEach(session.configuration.guest == .macOS ? [Kind.none, .mac] : [Kind.none, .virtio]) { item in
                    Text(item.rawValue).tag(item)
                }
            }

            switch session.configuration.graphics {
            case .none:
                EmptyView()

            case .virtio(let scanouts):
                ForEach(scanouts.indices, id: \.self) { index in
                    HStack {
                        TextField("Width", value: scanoutBinding(index, \.width), format: .number)
                            .frame(width: 90)
                        Text("×")
                        TextField("Height", value: scanoutBinding(index, \.height), format: .number)
                            .frame(width: 90)
                        Text("pixels")
                            .foregroundStyle(.secondary)
                        Spacer()
                        if scanouts.count > 1 {
                            Button(role: .destructive) {
                                session.edit { $0.graphics = .virtio(scanouts: scanouts.enumerated().filter { $0.offset != index }.map(\.element)) }
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                Button("Add Scanout") {
                    session.edit { $0.graphics = .virtio(scanouts: scanouts + [DisplaySize(width: 1280, height: 800)]) }
                }

            case .macDisplays(let displays):
                ForEach(displays.indices, id: \.self) { index in
                    HStack {
                        TextField("Width", value: macDisplayBinding(index, \.width), format: .number)
                            .frame(width: 90)
                        Text("×")
                        TextField("Height", value: macDisplayBinding(index, \.height), format: .number)
                            .frame(width: 90)
                        TextField("PPI", value: macDisplayBinding(index, \.pixelsPerInch), format: .number)
                            .frame(width: 70)
                        Text("PPI").foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
        }
    }

    private func scanoutBinding(_ index: Int, _ keyPath: WritableKeyPath<DisplaySize, Int>) -> Binding<Int> {
        Binding(
            get: {
                if case .virtio(let scanouts) = session.configuration.graphics, scanouts.indices.contains(index) {
                    return scanouts[index][keyPath: keyPath]
                }
                return 0
            },
            set: { value in
                session.edit {
                    if case .virtio(var scanouts) = $0.graphics, scanouts.indices.contains(index) {
                        scanouts[index][keyPath: keyPath] = value
                        $0.graphics = .virtio(scanouts: scanouts)
                    }
                }
            }
        )
    }

    private func macDisplayBinding(_ index: Int, _ keyPath: WritableKeyPath<MacDisplay, Int>) -> Binding<Int> {
        Binding(
            get: {
                if case .macDisplays(let displays) = session.configuration.graphics, displays.indices.contains(index) {
                    return displays[index][keyPath: keyPath]
                }
                return 0
            },
            set: { value in
                session.edit {
                    if case .macDisplays(var displays) = $0.graphics, displays.indices.contains(index) {
                        displays[index][keyPath: keyPath] = value
                        $0.graphics = .macDisplays(displays)
                    }
                }
            }
        )
    }
}

// MARK: - Input and audio

struct InputAudioSection: View {
    let session: VirtualMachineSession

    var body: some View {
        Section("Input and Audio") {
            Picker("Keyboard", selection: session.binding(\.keyboard)) {
                Text("Apple keyboard").tag(KeyboardKind.mac)
                Text("USB keyboard").tag(KeyboardKind.usb)
            }
            Picker("Pointing device", selection: session.binding(\.pointingDevice)) {
                Text("Apple trackpad").tag(PointingKind.macTrackpad)
                Text("USB screen pointer").tag(PointingKind.usbScreenCoordinate)
            }
            Toggle("Play guest audio on this Mac", isOn: Binding(
                get: { session.configuration.audio.outputEnabled },
                set: { value in session.edit { $0.audio.outputEnabled = value } }
            ))
            Toggle("Send this Mac's microphone to the guest", isOn: Binding(
                get: { session.configuration.audio.inputEnabled },
                set: { value in session.edit { $0.audio.inputEnabled = value } }
            ))
            if session.configuration.audio.inputEnabled {
                Text("The first start asks for microphone access. Deny it to keep the guest silent on input.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Devices

struct DevicesSection: View {
    let session: VirtualMachineSession

    var body: some View {
        Section("Devices") {
            Toggle("USB controller (XHCI)", isOn: session.binding(\.usbControllerEnabled))
            Toggle("Socket device (vsock)", isOn: session.binding(\.vsockEnabled))
            Toggle("Entropy device (virtio-rng)", isOn: session.binding(\.entropyEnabled))
            Toggle("Memory balloon", isOn: session.binding(\.memoryBalloonEnabled))
            Toggle("Clipboard sharing (SPICE agent)", isOn: session.binding(\.clipboardSharing))
        }

        SerialPortsSection(session: session)
    }
}

struct SerialPortsSection: View {
    let session: VirtualMachineSession

    var body: some View {
        Section {
            ForEach(session.configuration.serialPorts.indices, id: \.self) { index in
                HStack {
                    TextField("Name", text: Binding(
                        get: { session.configuration.serialPorts[index].name },
                        set: { value in session.edit { $0.serialPorts[index].name = value } }
                    ))
                    .frame(maxWidth: 160)
                    Picker("Output", selection: Binding(
                        get: { session.configuration.serialPorts[index].attachment },
                        set: { value in session.edit { $0.serialPorts[index].attachment = value } }
                    )) {
                        Text("Disconnected").tag(SerialAttachment.none)
                        Text("Log file").tag(SerialAttachment.logFile)
                        Text("Live console").tag(SerialAttachment.hostPipe)
                    }
                    .frame(maxWidth: 260)
                    Spacer()
                    Button(role: .destructive) {
                        session.edit { $0.serialPorts.remove(at: index) }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove serial port")
                }
            }
            Button("Add Serial Port") {
                let number = session.configuration.serialPorts.count + 1
                session.edit { $0.serialPorts.append(SerialPort(name: "serial\(number)")) }
            }
        } header: {
            Text("Serial Ports")
        } footer: {
            Text("A live console shows output in the Serial tab. A log file records output to the machine bundle.")
        }
    }
}
