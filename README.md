<div align="center">

<img src="Resources/AppIcon.svg" width="128" alt="SiliconVirt app icon">

# SiliconVirt

**A native SwiftUI front end for Apple's Virtualization framework.**
Create, run, and tune Linux and macOS virtual machines on Apple silicon, with every framework feature in a clean Mac interface.

[![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-blue)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-6.2-orange)](#requirements)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.3.0-lightgrey)](CHANGELOG.md)

<p align="center"><img src="docs/boot.png" width="720" alt="SiliconVirt window while a Debian machine boots"></p>

</div>

---

## Contents

- [Why SiliconVirt](#why-siliconvirt)
- [Features](#features)
- [Requirements](#requirements)
- [Install and build](#install-and-build)
- [Usage examples](#usage-examples)
- [Where your machines live](#where-your-machines-live)
- [Architecture](#architecture)
- [Feature coverage matrix](#feature-coverage-matrix)
- [Entitlements](#entitlements)
- [Development](#development)
- [Versioning and commits](#versioning-and-commits)
- [Vibe-coded notes](#vibe-coded-notes)
- [License](#license)

---

## Why SiliconVirt

Apple's Virtualization framework is fast, secure, and free. Driving it directly means writing Swift for every disk, network, and device. SiliconVirt turns each of those into a form.

- **Everything is a form.** Every device the framework offers has an editor.
- **Machines are folders.** Each machine is a self-contained `.svvm` bundle you can copy, back up, or move.
- **No third-party code.** SiliconVirt depends only on Apple frameworks.
- **Safe by default.** Hardware edits are locked while a machine runs, and the framework validates each configuration before boot.

## Features

| | Area | What you get |
| :-: | --- | --- |
| 🐧 | **Guests** | Linux (UEFI or direct kernel boot) and macOS (restore image download or local IPSW) |
| ⏯️ | **Lifecycle** | Start, pause, resume, shut down, force stop, save and restore state |
| 💾 | **Storage** | VirtIO block, NVMe, USB mass storage. New, existing, ISO, block device, network block |
| 🌐 | **Networking** | NAT, bridged, Unix datagram socket, vmnet shared and host-only, MAC control |
| 📁 | **Sharing** | VirtIO-FS folder shares (single or multiple), read-only mounts, Rosetta for Linux |
| 🖥️ | **Display** | VirtIO GPU scanouts, Mac displays with PPI, system key capture, auto-resize |
| ⌨️ | **Input** | Apple or USB keyboard, Apple trackpad or USB screen pointer |
| 🔊 | **Audio** | Host output and microphone input via VirtIO sound |
| 🔌 | **Devices** | Serial ports, vsock, entropy, memory balloon, XHCI USB, SPICE clipboard |
| 📸 | **Snapshots** | Named saved states with size and date. Restore and delete |
| 🧰 | **Tools** | Sidebar context menu, menu bar commands, Settings diagnostics, bundle-based library |

## Requirements

- Apple silicon Mac
- macOS 26 or later
- Xcode 27 or the Swift 6.2 toolchain, to build from source
- A restore image for macOS guests (SiliconVirt can download the latest supported one)

## Install and build

```bash
git clone https://github.com/gloomy-rebel/SiliconVirt.git
cd SiliconVirt

swift test                    # run the test suite
scripts/make-app.sh           # build and sign dist/SiliconVirt.app
open dist/SiliconVirt.app
```

To sign with your own identity:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/make-app.sh
```

---

## Usage examples

Each example walks through one part of the interface. Menu paths use `Machine ▸ …`.

<details open>
<summary><b>1. Create a Linux machine from an installer ISO</b></summary>

1. Click **+** in the toolbar, or press **⌘N**.
2. Enter a name, such as `Debian 13`.
3. Keep **Guest** on **Linux**.
4. Set **Virtual CPUs** to `4`, **Memory** to `8 GiB`, and **Disk** to `40 GiB`.
5. Under **Boot**, keep **UEFI with installer ISO** and click **Choose…** next to **Installer ISO**. Pick `debian-13-arm64-netinst.iso`.
6. Click **Create**.

The disk is a sparse raw image, so `40 GiB` takes almost no space until the guest writes to it. Start the machine from the toolbar and the installer boots from the ISO.

```text
Storage (after creation)
  Disk        VirtIO block   disks/disk0.img   sparse 40 GB
  Installer   USB mass       ISO image         read-only
```


<p align="center"><img src="docs/new-machine.png" width="720" alt="New Machine sheet with the Debian installer ISO selected"></p>

</details>

<details open>
<summary><b>2. Boot a Linux kernel directly</b></summary>

Direct boot skips firmware. It suits kernels you build yourself.

1. **+** → **Guest: Linux** → **Boot method: Linux kernel**.
2. **Kernel:** choose `vmlinuz-arm64`.
3. **Initial ramdisk:** choose `initrd.img`, or leave it as **None**.
4. **Command line:** keep `console=hvc0`, and add `root=/dev/vda1` if that disk is the root.
5. Click **Create**.

To change an existing machine, open **Hardware ▸ Boot** and choose **Use Linux kernel boot instead**. Choose **Use UEFI boot instead** to switch back.

</details>

<details open>
<summary><b>3. Create a macOS machine</b></summary>

1. **+** → **Guest: macOS**.
2. Set **Virtual CPUs** to `4`, **Memory** to `8 GiB`, and **Disk** to `64 GiB`.
3. Under **macOS**, choose **Download latest supported** for the newest restore image Apple lists for your Mac, or **Use an IPSW file** and pick a local `.ipsw`.
4. Click **Create**.

A progress card shows the download, then **Installing macOS…**. The guest restarts several times, so keep the window open. When the install finishes, the machine is **Stopped** and ready to start. Finish Setup Assistant in the console.

> [!NOTE]
> The download is about 15–20 GB. Keep the app open until the progress card disappears.


<p align="center"><img src="docs/new-machine-macos.png" width="720" alt="New Machine sheet set to macOS"></p>

</details>

<details open>
<summary><b>4. Start, pause, resume, and shut down</b></summary>

| Action | Toolbar | Menu | Shortcut |
| --- | --- | --- | --- |
| Start | ▶ Start | Machine ▸ Start | `⌘R` |
| Pause | ⏸ Pause | Machine ▸ Pause | `⇧⌘P` |
| Resume | ⏯ Resume | Machine ▸ Resume | `⇧⌘P` |
| Ask the guest to shut down | ⏻ Shut Down | Machine ▸ Shut Down | `⌘.` |
| Power off immediately | ■ Force Stop | Machine ▸ Force Stop | `⌥⌘.` |

The sidebar dot is green while running, yellow while paused, and orange during a transition.

</details>

<details open>
<summary><b>5. Manage machines from the sidebar context menu</b></summary>

Right-click any machine in the sidebar:

| Item | Enabled when | What it does |
| --- | --- | --- |
| **Start** | Stopped | Boots the machine |
| **Shut Down** | Running or paused | Asks the guest to power off |
| **Force Stop** | Running or paused | Cuts power immediately |
| **Rename…** | Stopped | Changes the name and renames the folder on disk |
| **Duplicate** | Stopped | Copies the disks into "<name> Copy" with a new machine identifier. Snapshots are not copied |
| **Delete…** | Any time | Asks first, then moves the folder to the Trash |

Rename and Duplicate are disabled while a machine runs, because copying or moving a live disk could corrupt it.


<p align="center"><img src="docs/context-menu.png" width="720" alt="Sidebar context menu for a stopped machine"></p>

</details>

<details open>
<summary><b>6. Add storage</b></summary>

Open **Hardware ▸ Storage** and click **Add Storage**:

- **New Disk Image…** creates a sparse raw file in the bundle's `disks` folder. Choose a size from 1 to 4096 GiB and an interface.
- **Existing Disk Image…** attaches a raw image you already have. Changes apply to that file.
- **Installer ISO…** attaches an ISO read-only over USB.
- **Block Device or Raw File…** attaches a file or device through a file handle.
- **Network Block Device…** serves a disk over a URL such as `nbd://192.168.1.10:10809`, with a timeout and a read-only option.

Each device also has a label, an interface (VirtIO block, NVMe, or USB mass storage), read-only mode, caching (**Automatic**, **Uncached**, **Cached**), and a sync mode (**Full**, **Fsync**, **None**). Block devices support only Full or None. Fsync maps to Full.


<p align="center"><img src="docs/hardware-cpu-storage.png" width="720" alt="Hardware tab showing CPU, memory, boot, and storage"></p>

</details>

<details open>
<summary><b>7. Configure networking</b></summary>

Open **Hardware ▸ Network**:

- **NAT** (default): the guest reaches the internet through your Mac. No setup.
- **Bridged:** pick a host interface such as `en0`. Needs an Apple-granted networking entitlement.
- **Unix datagram socket:** enter a peer socket path such as `/tmp/switch.sock` and an MTU (576–65535). SiliconVirt connects to a switch you run.
- **vmnet shared** and **vmnet host-only:** system-managed networks. Need `com.apple.vm.networking`.

Each device has a label. Set a fixed MAC in the **MAC** field, click **Generate** for a random locally administered address, or click **Automatic** to let the framework choose.

```text
NAT       02:5a:11:c4:9e:07   Automatic
Socket    02:5a:11:c4:9e:08   /tmp/switch.sock   MTU 1500
```


<p align="center"><img src="docs/hardware-network.png" width="720" alt="Hardware tab showing the network section"></p>

</details>

<details open>
<summary><b>8. Share folders with the guest</b></summary>

Open **Hardware ▸ Shared Folders** and choose **Add Shared Folder Device ▸ Folder Share (VirtIO-FS)**.

1. Set **Tag** to `projects`.
2. Click **Choose…** and pick a host folder, such as `~/Developer`.
3. Turn on **Read-only** if the guest should not write.

Mount it in a Linux guest:

```bash
sudo mkdir -p /mnt/projects
sudo mount -t virtiofs projects /mnt/projects
```

For several folders under one tag, choose **Multiple Folders**, then **Add Folder** for each one. Each folder has a name, which becomes a subfolder under the tag. macOS guests see the share under `/Volumes/My Shared Files`.

</details>

<details open>
<summary><b>9. Use Rosetta for Linux</b></summary>

Rosetta lets Linux guests run x86_64 binaries at near-native speed.

1. **Hardware ▸ Shared Folders** → **Add Shared Folder Device ▸ Rosetta for Linux**.
2. The status line reads **Rosetta: Available but not installed**. Click **Install Rosetta**.
3. When it reads **Rosetta: Installed.**, mount the share in the guest:

```bash
sudo mkdir -p /mnt/rosetta
sudo mount -t virtiofs rosetta /mnt/rosetta
```

Registering Rosetta as a `binfmt_misc` handler is a separate, optional step. The exact registration string depends on your distribution and kernel, so follow Apple's and your distribution's current Rosetta guide for it.

Rosetta works only for Linux guests.

</details>

<details open>
<summary><b>10. Graphics and displays</b></summary>

Open **Hardware ▸ Graphics**:

- **Linux:** choose **VirtIO GPU**, then edit each scanout's width and height. Add more scanouts for multiple monitors.
- **macOS:** choose **Mac displays**. Set width, height, and pixels per inch, for example `2560 × 1600 @ 226 PPI`. The guest scales its UI to the PPI.
- **None:** a headless machine, useful for servers and serial-only setups.

Turn on **Automatically reconfigure display** in the console, and the guest resizes when you resize the window.

</details>

<details open>
<summary><b>11. Audio and input</b></summary>

Open **Hardware ▸ Input and Audio**:

- **Keyboard:** **Apple keyboard** for macOS guests, **USB keyboard** for Linux.
- **Pointing device:** **Apple trackpad** for macOS, **USB screen pointer** for Linux.
- **Play guest audio on this Mac:** sends guest sound to your default output.
- **Send this Mac's microphone to the guest:** asks for microphone access the first time you start the machine.

</details>

<details open>
<summary><b>12. Serial console</b></summary>

Serial ports carry plain text, which is handy for installers and kernel logs.

1. **Hardware ▸ Serial Ports:** keep the default **console** port and set **Output** to **Live console**.
2. Start the machine and open the **Serial** tab.
3. Type in the field at the bottom and press Return to send text to the guest.

Choose **Log file** to record output to `logs/serial-<id>.log` in the bundle, and view it in the Serial tab. Choose **Disconnected** to drop the port.

```text
Serial · console · Live console
[    0.000000] Linux version 6.12.0 (root@builder) ...
[    1.203841] EFI stub: Booting Linux Kernel...
debian login:
```


<p align="center"><img src="docs/serial.png" width="720" alt="Serial tab with the live console"></p>

</details>

<details open>
<summary><b>13. Clipboard, vsock, entropy, balloon, and USB</b></summary>

Open **Hardware ▸ Devices** and turn on what you need:

- **Clipboard sharing (SPICE agent):** copy and paste between host and guest. Install `spice-vdagent` in Linux. macOS guests need no extra agent.
- **Socket device (vsock):** host–guest sockets for agents and file transfer tools.
- **Entropy device (virtio-rng):** a hardware random source for the guest. Keep it on.
- **Memory balloon:** lets the host reclaim unused guest memory.
- **USB controller (XHCI):** needed for USB devices. Installer ISOs on USB storage turn it on automatically.


<p align="center"><img src="docs/hardware-devices.png" width="720" alt="Hardware tab showing graphics, input, audio, devices, and serial ports"></p>

</details>

<details open>
<summary><b>14. Snapshots: save and restore state</b></summary>

The **Snapshots** tab saves the machine's memory and devices, so you can resume from that exact moment.

1. Start the machine and let it reach the state you want to keep.
2. In **Take a Snapshot**, type `Before upgrade` and click **Save State**. The machine pauses, saves, and resumes.
3. Shut the machine down, click **Restore** on the snapshot, and confirm **Restore and Resume**.

```text
Before upgrade     Today, 6:20 PM · 3.1 GB
Clean install      Yesterday, 9:02 AM · 2.4 GB
```

Restoring discards unsaved work since the snapshot. Delete a snapshot to free its space.


<p align="center"><img src="docs/snapshots.png" width="720" alt="Snapshots tab with the save-state form"></p>

</details>

<details open>
<summary><b>15. Menu bar, shortcuts, and diagnostics</b></summary>

The **Machine** menu acts on the sidebar selection:

| Item | Shortcut |
| --- | --- |
| New Machine… | `⌘N` |
| Start | `⌘R` |
| Pause / Resume | `⇧⌘P` |
| Shut Down | `⌘.` |
| Force Stop | `⌥⌘.` |
| Save Snapshot… | — |
| Show in Finder | — |
| Delete Machine… | — |

Open **SiliconVirt ▸ Settings…** for diagnostics: whether virtualization is supported, Rosetta status, bridgeable interfaces, the host's maximum vCPU count and memory, and the path to your machines folder. Check this pane first when a machine won't start.


<p align="center"><img src="docs/settings.png" width="720" alt="SiliconVirt Settings diagnostics window"></p>

</details>

---

## Where your machines live

Each machine is one folder:

```text
~/Library/Containers/rebel.gloomy.SiliconVirt/Data/Library/Application Support/SiliconVirt/Machines/
└── Debian 13.svvm/
    ├── vm.json                    configuration (editable when stopped)
    ├── platform/                  machine identity, EFI or macOS platform files
    ├── disks/                     disk images
    ├── snapshots/                 saved states (.vzstate) and metadata
    ├── logs/                      serial logs
    └── restore/                   downloaded macOS restore images
```

Copy the folder to back up a machine. Keep `platform/` with its disk, because it holds the machine's identity. Deleting a machine moves its folder to the Trash.

## Architecture

```text
SiliconVirt (SwiftUI app)
 ├── Views        sidebar, detail tabs, console, hardware editors, wizard
 ├── AppModel     library, sessions, machine creation and actions
 └── uses ▼
SiliconVirtKit (UI-free library)
 ├── Model        VMConfiguration (Codable, validated)
 ├── Library      VMLibrary, VMBundle, DiskImage, BookmarkResolver
 ├── Builder      VirtualMachineBuilder: model → VZVirtualMachineConfiguration
 ├── Runtime      VirtualMachineSession, RuntimeResources, SnapshotStore, host networking
 └── Install      MachineProvisioner, RestoreImageService, RosettaSupport
        ▼
Virtualization.framework · vmnet · Foundation
```

The model is the source of truth. The UI edits `vm.json`, and the builder turns it into framework objects on every start, so a machine always runs exactly what its configuration says.

## Feature coverage matrix

| Framework API | Model | UI |
| --- | --- | --- |
| `VZEFIBootLoader`, `VZEFIVariableStore` | `.efi` | Boot |
| `VZLinuxBootLoader` | `.linuxKernel` | Boot |
| `VZMacOSBootLoader`, `VZMacPlatformConfiguration` | `.macOS` | Wizard, install |
| `VZGenericPlatformConfiguration`, `VZGenericMachineIdentifier` | Linux identity | Automatic |
| `VZMacOSRestoreImage`, `VZMacOSInstaller` | Restore source | Wizard, install progress |
| `VZVirtioBlockDeviceConfiguration` | `.virtioBlock` | Storage |
| `VZNVMExpressControllerDeviceConfiguration` | `.nvme` | Storage |
| `VZUSBMassStorageDeviceConfiguration`, `VZXHCIControllerConfiguration` | `.usbMassStorage` | Storage, Devices |
| `VZDiskImageStorageDeviceAttachment` | Disk image | Storage |
| `VZDiskBlockDeviceStorageDeviceAttachment` | Block device | Storage |
| `VZNetworkBlockDeviceStorageDeviceAttachment` | Network block | Storage |
| `VZNATNetworkDeviceAttachment` | NAT | Network |
| `VZBridgedNetworkDeviceAttachment` | Bridged | Network |
| `VZFileHandleNetworkDeviceAttachment` | Unix datagram socket | Network |
| `VZVmnetNetworkDeviceAttachment` | vmnet shared, host-only | Network |
| `VZVirtioNetworkDeviceConfiguration`, `VZMACAddress` | MAC addresses | Network |
| `VZVirtioFileSystemDeviceConfiguration`, `VZSingleDirectoryShare`, `VZMultipleDirectoryShare` | Folder shares | Shared Folders |
| `VZLinuxRosettaDirectoryShare` | Rosetta | Shared Folders |
| `VZVirtioGraphicsDeviceConfiguration` | VirtIO GPU | Graphics |
| `VZMacGraphicsDeviceConfiguration` | Mac displays | Graphics |
| `VZMacKeyboardConfiguration`, `VZUSBKeyboardConfiguration` | Keyboard | Input and Audio |
| `VZMacTrackpadConfiguration`, `VZUSBScreenCoordinatePointingDeviceConfiguration` | Pointer | Input and Audio |
| `VZVirtioSoundDeviceConfiguration` | Output and input streams | Input and Audio |
| `VZVirtioConsoleDeviceSerialPortConfiguration` | Serial ports | Serial Ports, Serial tab |
| `VZFileSerialPortAttachment`, `VZFileHandleSerialPortAttachment` | Log file, live console | Serial |
| `VZVirtioConsoleDeviceConfiguration`, `VZSpiceAgentPortAttachment` | Clipboard | Devices |
| `VZVirtioSocketDeviceConfiguration` | vsock | Devices |
| `VZVirtioEntropyDeviceConfiguration` | Entropy | Devices |
| `VZVirtioTraditionalMemoryBalloonDeviceConfiguration` | Balloon | Devices |
| `VZVirtualMachine` start, pause, resume, stop, requestStop | Lifecycle | Toolbar, menu, context menu |
| `saveMachineStateTo`, `restoreMachineStateFrom` | Snapshots | Snapshots |
| `VZVirtualMachineView` | Console | Console |
| `VZVirtualMachineDelegate` | Stop events | Status, errors |

**Not in this release:** USB passthrough (`VZUSBPassthroughDeviceConfiguration`, macOS 27 with the AccessoryAccess framework), custom VirtIO devices (need developer code), macOS 27 guest provisioning and VM labels, and macOS recovery start options.

## Entitlements

`Resources/SiliconVirt.entitlements` requests:

| Key | Why |
| --- | --- |
| `com.apple.security.app-sandbox` | Sandboxed app |
| `com.apple.security.virtualization` | Run virtual machines |
| `com.apple.security.files.user-selected.read-write` | ISOs, IPSWs, shared folders |
| `com.apple.security.files.bookmarks.app-scope` | Reopen those files later |
| `com.apple.security.network.client` and `.server` | NAT and network devices |
| `com.apple.security.device.audio-input` | Microphone for guest audio input |

Bridged and vmnet networks also need `com.apple.vm.networking`. Apple grants that entitlement on request, so add it to the entitlements file only after you have it.

## Development

```text
Package.swift
Sources/
  SiliconVirtKit/     library: model, builder, runtime, install
  SiliconVirtApp/     SwiftUI app
Tests/
  SiliconVirtKitTests/
Resources/            Info.plist, entitlements, app icon (SVG and ICNS)
scripts/make-app.sh   builds and signs dist/SiliconVirt.app
```

- `swift test` covers the model, bundles, disks, snapshots, duplicate and rename, and the builder's mapping. The builder tests skip framework validation, because it needs the entitlement.
- Keep `structuralIssues()` in step with any new model rule.
- For a new framework feature: add it to `VirtualMachineBuilder`, then add a UI editor and a test.

## Versioning and commits

- [Semantic Versioning](https://semver.org/). Current release: **0.3.0**.
- [Conventional Commits](https://www.conventionalcommits.org/), such as `feat(kit): …`, `fix(ui): …`, `docs: …`.
- [Keep a Changelog](https://keepachangelog.com/) format in [CHANGELOG.md](CHANGELOG.md).

## Vibe-coded notes

This project was built in one pass with an AI coding assistant, and it shows in places. Honest notes on what happened and what is still rough:

- **The shape came from the framework headers.** Most names were checked against the macOS 27 SDK, including several renames (`restoreMachineStateFrom(url:)`, `VZMacOSInstaller(virtualMachine:restoringFromImageAt:)`, `isForcedReadOnly:`). The compiler caught each one.
- **Unit tests cover the logic, not the hypervisor.** Booting a real guest needs a signed build and an installer, so the end-to-end path (boot a Linux ISO, install macOS, save and restore) is the first thing to test on your own machine.
- **Some UI copy is aspirational.** The Linux mount commands are standard recipes, but check them against your distribution.
- **Snapshots are a thin layer over framework save and restore.** They are fast but tied to the exact configuration, so editing hardware after a snapshot may make it unrestorable. The framework enforces this; SiliconVirt does not yet warn about it.
- **Serial live console output is buffered in memory** and capped at 200 KB per port. Use a log file for long sessions.
- **Machines must be stopped to edit.** This is deliberate, because the framework cannot change devices on a running machine.
- **The Swift language mode is 5.** The app targets Swift 6.2 tooling, but the framework's Objective-C completion handlers are not fully `Sendable`-annotated, so strict concurrency would produce noise without benefit yet.

If you find a rough edge, open an issue. Honest bug reports are the best part of a vibe-coded project.

## License

SiliconVirt is released under the [MIT License](LICENSE).

Copyright © 2026 Gloomy Rebel.

<div align="center">

Built with SwiftUI, AppKit, and Apple's Virtualization framework.

</div>
