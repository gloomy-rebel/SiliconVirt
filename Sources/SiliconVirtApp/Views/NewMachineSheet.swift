import SwiftUI
import UniformTypeIdentifiers
import SiliconVirtKit

/// Guided creation of a Linux or macOS machine. Creation runs in `AppModel.createMachine`.
struct NewMachineSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var draft = MachineDraft()
    @State private var failure: String?

    private var hostMemoryGiB: Int {
        Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024 * 1024))
    }

    private var canCreate: Bool {
        guard !draft.name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        switch draft.guest {
        case .linux:
            if draft.linuxBoot == .kernel { return draft.kernel != nil }
            return true
        case .macOS:
            return draft.macSource == .download || draft.ipsw != nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("New Machine").font(.title2.bold())
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 8)

            Form {
                Section("General") {
                    TextField("Name", text: $draft.name)
                    Picker("Guest", selection: $draft.guest) {
                        ForEach(GuestOperatingSystem.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Resources") {
                    Stepper(value: $draft.cpuCount, in: 1...max(1, ProcessInfo.processInfo.processorCount)) {
                        LabeledContent("Virtual CPUs", value: "\(draft.cpuCount)")
                    }
                    Stepper(value: $draft.memoryGiB, in: 2...max(2, hostMemoryGiB), step: 1) {
                        LabeledContent("Memory", value: "\(draft.memoryGiB) GiB")
                    }
                    Stepper(value: $draft.diskGiB, in: 8...2048, step: 8) {
                        LabeledContent("Disk", value: "\(draft.diskGiB) GiB (sparse)")
                    }
                }

                if draft.guest == .linux {
                    Section("Boot") {
                        Picker("Method", selection: $draft.linuxBoot) {
                            ForEach(MachineDraft.LinuxBoot.allCases) { Text($0.rawValue).tag($0) }
                        }
                        if draft.linuxBoot == .efi {
                            FileChooserField(title: "Installer ISO", reference: $draft.installerISO,
                                             contentTypes: [UTType(filenameExtension: "iso") ?? .data],
                                             placeholder: "None (boot an existing disk)")
                        } else {
                            FileChooserField(title: "Kernel", reference: $draft.kernel, contentTypes: [.data, .item])
                            FileChooserField(title: "Initial ramdisk", reference: $draft.initramfs,
                                             contentTypes: [.data, .item], placeholder: "None")
                            TextField("Command line", text: $draft.commandLine)
                                .font(.body.monospaced())
                        }
                    }
                } else {
                    Section {
                        Picker("Restore image", selection: $draft.macSource) {
                            ForEach(MachineDraft.MacSource.allCases) { Text($0.rawValue).tag($0) }
                        }
                        if draft.macSource == .localFile {
                            FileChooserField(title: "IPSW", reference: $draft.ipsw,
                                             contentTypes: [UTType(filenameExtension: "ipsw") ?? .data],
                                             placeholder: "Choose an IPSW")
                        }
                    } header: {
                        Text("macOS")
                    } footer: {
                        Text("Downloading fetches the newest macOS that Apple lists for this Mac. Installation takes a while and restarts the guest several times.")
                    }
                }

                if let failure {
                    Section {
                        Text(failure).foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Text("Sparse disks use space only as the guest writes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create") {
                    Task {
                        dismiss()
                        await model.createMachine(draft)
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canCreate)
            }
            .padding(20)
        }
        .frame(width: 560, height: 640)
    }
}
