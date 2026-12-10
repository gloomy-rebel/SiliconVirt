# SiliconVirt

**A native SwiftUI front end for Apple's Virtualization framework.**
Create, run, and tune Linux and macOS virtual machines on Apple silicon, with every framework feature exposed in a clean Mac interface.

[![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-blue)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-6.2-orange)](#requirements)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.1.0-lightgrey)](CHANGELOG.md)

> ![Hero screenshot of SiliconVirt showing a running Linux machine next to its hardware editor](docs/hero.png)
>
> *Screenshot placeholder. Add `docs/hero.png` after your first run.*

---

## Table of contents

- [Why SiliconVirt](#why-siliconvirt)
- [Features](#features)
- [Requirements](#requirements)
- [Install and build](#install-and-build)
- [Tour of the interface](#tour-of-the-interface)
- [Usage examples](#usage-examples)
  - [1. Create a Linux machine from an installer ISO](#1-create-a-linux-machine-from-an-installer-iso)
  - [2. Boot a Linux kernel directly](#2-boot-a-linux-kernel-directly)
  - [3. Create a macOS machine](#3-create-a-macos-machine)
  - [4. Start, pause, resume, and shut down](#4-start-pause-resume-and-shut-down)
  - [5. Add storage](#5-add-storage)
  - [6. Configure networking](#6-configure-networking)
  - [7. Share folders with the guest](#7-share-folders-with-the-guest)
  - [8. Use Rosetta for Linux](#8-use-rosetta-for-linux)
  - [9. Graphics and displays](#9-graphics-and-displays)
  - [10. Audio and input](#10-audio-and-input)
  - [11. Serial console](#11-serial-console)
  - [12. Clipboard, vsock, entropy, balloon, and USB](#12-clipboard-vsock-entropy-balloon-and-usb)
  - [13. Snapshots: save and restore state](#13-snapshots-save-and-restore-state)
  - [14. Menu bar and keyboard shortcuts](#14-menu-bar-and-keyboard-shortcuts)
  - [15. Diagnostics](#15-diagnostics)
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

Apple's Virtualization framework is fast, secure, and free, but driving it means writing Swift for every disk, network, and device. SiliconVirt does that work for you:

- **Everything is a form.** Every device the framework offers has an editor.
- **Machines are folders.** Each machine is a self-contained `.svvm` bundle you can copy, back up, or move.
- **No third-party code.** SiliconVirt depends only on Apple frameworks.
- **Safe by default.** Hardware edits are locked while a machine runs, and the framework validates every configuration before boot.

## Features

| Area | What you get |
| --- | --- |
| **Guests** | Linux (UEFI or direct kernel boot) and macOS (restore image download or local IPSW) |
| **Lifecycle** | Start, pause, resume, shut down, force stop, save and restore state |
| **Storage** | VirtIO block, NVMe, USB mass storage; new, existing, ISO, block device, network block |
| **Networking** | NAT, bridged, Unix datagram socket, vmnet shared and host-only, MAC address control |
| **Sharing** | VirtIO-FS folder shares (single or multiple), read-only mounts, Rosetta for Linux |
| **Display** | VirtIO GPU scanouts, Mac displays with PPI, system key capture, auto-resize |
| **Input** | Apple or USB keyboard, Apple trackpad or USB screen pointer |
| **Audio** | Host output and microphone input via VirtIO sound |
| **Devices** | Serial ports (live console or log), vsock, entropy, memory balloon, XHCI USB, SPICE clipboard |
| **Snapshots** | Named saved states with size and date, restore and delete |
| **Tools** | Menu bar commands, a Settings diagnostics pane, and a bundle-based library |

## Requirements

- Apple silicon Mac
- macOS 26 or later
- Xcode 27 or later (or the Swift 6.2 toolchain) to build from source
- Restore images for macOS guests, or an internet connection to download the latest supported one

## Install and build

```bash
git clone https://github.com/gloomy-rebel/SiliconVirt.git
cd SiliconVirt

# Run the tests
swift test

# Build SiliconVirt.app (release, ad-hoc signed with the virtualization entitlement)
scripts/make-app.sh

open dist/SiliconVirt.app
```

Use the Swift package directly for development:

```bash
swift run SiliconVirt        # runs without the app bundle; virtualization needs the bundle's entitlement
```

To sign with your own identity:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/make-app.sh
```

---

## Tour of the interface

```
┌──────────────┬──────────────────────────────────────────────────────────┐
│ Machines     │  Overview · Console · Hardware · Serial · Snapshots      │
│              ├──────────────────────────────────────────────────────────┤
│ ● Debian     │                                                          │
│   Running    │   Machine detail, console, or hardware editor            │
│              │                                                          │
│ ○ Sonoma     │                                                          │
│   Stopped    │                                                          │
│              │                                                          │
│     [ + ]    │                                                          │
└──────────────┴──────────────────────────────────────────────────────────┘
```

- **Sidebar**: every machine in your library with a live status dot.
- **Toolbar**: start, pause, resume, shut down, and force stop, plus **+** for a new machine.
- **Segmented tabs**: Overview, Console, Hardware, Serial, and Snapshots.

---

## Usage examples

Each example walks through the UI. Menu paths use `Machine ▸ …`.

### 1. Create a Linux machine from an installer ISO

1. Click **+** (or press **⌘N**).
2. Enter a name, for example `Debian 13`.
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

### 2. Boot a Linux kernel directly

Direct boot skips firmware and is useful for kernels you build yourself.

1. **+** → **Guest: Linux** → **Boot method: Linux kernel**.
2. **Kernel**: choose `vmlinuz-arm64`.
3. **Initial ramdisk**: choose `initrd.img` (or leave it as **None**).
4. **Command line**: keep `console=hvc0` and add `root=/dev/vda1` if your disk is the root.
5. Create the machine.

On an existing machine, open **Hardware ▸ Boot** and choose **Use Linux kernel boot instead**. To switch back, choose **Use UEFI boot instead**.

### 3. Create a macOS machine

1. **+** → **Guest: macOS**.
2. Set **Virtual CPUs** to `4`, **Memory** to `8 GiB`, and **Disk** to `64 GiB`.
3. Under **macOS**, pick **Download latest supported** to fetch the newest restore image Apple lists for your Mac, or **Use an IPSW file** and choose a local `.ipsw`.
4. Click **Create**.

A progress card shows the download, then **Installing macOS…**. The guest restarts several times; leave the window open. When the install finishes the machine is **Stopped**, ready to start. Complete Setup Assistant in the console.

> The download is large (about 15–20 GB). Keep the app open until the progress card disappears.

### 4. Start, pause, resume, and shut down

| Action | Toolbar | Menu | Shortcut |
| --- | --- | --- | --- |
| Start | ▶ Start | Machine ▸ Start | ⌘R |
| Pause | ⏸ Pause | Machine ▸ Pause | ⇧⌘P |
| Resume | ⏯ Resume | Machine ▸ Resume | ⇧⌘P |
| Ask the guest to shut down | ⏻ Shut Down | Machine ▸ Shut Down | ⌘. |
| Power off immediately | ■ Force Stop | Machine ▸ Force Stop | ⌥⌘. |

The sidebar dot turns green while running, yellow while paused, and orange during transitions.

### 5. Add storage

Open **Hardware ▸ Storage** and click **Add Storage**. Each entry is a menu item:

- **New Disk Image…** creates a sparse raw file in the bundle's `disks` folder. Choose a size from 1 to 4096 GiB and an interface.
- **Existing Disk Image…** attaches a raw image you already have. Changes apply to that file.
- **Installer ISO…** attaches an ISO read-only over USB.
- **Block Device or Raw File…** attaches a file or device through a file handle.
- **Network Block Device…** serves a disk over a URL, for example `nbd://192.168.1.10:10809`, with a timeout and read-only option.

For each device you can change the label, the interface (VirtIO block, NVMe, or USB mass storage), read-only mode, caching (**Automatic**, **Uncached**, **Cached**), and sync mode (**Full**, **Fsync**, **None**). Block devices support only Full or None; Fsync maps to Full.

### 6. Configure networking

Open **Hardware ▸ Network**.

- **NAT** (default): the guest reaches the internet through your Mac. No setup.
- **Bridged**: pick a host interface such as `en0` from the list. Needs an Apple-granted networking entitlement.
- **Unix datagram socket**: enter a peer socket path such as `/tmp/switch.sock` and an MTU (576–65535). SiliconVirt connects to a switch you run, for example a userspace switch.
- **vmnet shared** and **vmnet host-only**: vmnet networks managed by the system. Require `com.apple.vm.networking`.

Each device has a **Label**. Set a fixed MAC with the **MAC** field, click **Generate** for a random locally administered address, or **Automatic** to let the framework choose.

```text
NAT       02:5a:11:c4:9e:07   Automatic
Socket    02:5a:11:c4:9e:08   /tmp/switch.sock   MTU 1500
```

### 7. Share folders with the guest

Open **Hardware ▸ Shared Folders** and choose **Add Shared Folder Device ▸ Folder Share (VirtIO-FS)**.

1. Set **Tag** to `projects`.
2. Click **Choose…** and pick a host folder such as `~/Developer`.
3. Turn on **Read-only** if the guest should not write.

Mount it in a Linux guest:

```bash
sudo mkdir -p /mnt/projects
sudo mount -t virtiofs projects /mnt/projects
```

For several folders under one tag, choose **Multiple Folders**, then **Add Folder** for each. Each folder has a name, which becomes a subfolder under the tag. macOS guests show the share under `/Volumes/My Shared Files`.

### 8. Use Rosetta for Linux

Rosetta lets Linux guests run x86_64 binaries at near-native speed.

1. **Hardware ▸ Shared Folders** → **Add Shared Folder Device ▸ Rosetta for Linux**.
2. The status line reads **Rosetta: Available but not installed**. Click **Install Rosetta**.
3. Once it reads **Rosetta: Installed.**, mount the share in the guest:

```bash
sudo mkdir -p /mnt/rosetta
sudo mount -t virtiofs rosetta /mnt/rosetta
echo ':rosetta:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/mnt/rosetta/rosetta:F' | sudo tee /proc/sys/fs/binfmt_misc/register
```

Rosetta works only for Linux guests.

### 9. Graphics and displays

Open **Hardware ▸ Graphics**.

- **Linux**: choose **VirtIO GPU**, then edit each scanout's width and height. Add more scanouts for multiple monitors.
- **macOS**: choose **Mac displays**. Set width, height, and pixels per inch (for example `2560 × 1600 @ 226 PPI`). The guest scales its UI to the PPI.
- **None**: a headless machine, useful for servers and serial-only setups.

Turn on **Automatically reconfigure display** in the Console and the guest resizes when you resize the window.

### 10. Audio and input

Open **Hardware ▸ Input and Audio**.

- **Keyboard**: **Apple keyboard** for macOS guests, **USB keyboard** for Linux.
- **Pointing device**: **Apple trackpad** for macOS, **USB screen pointer** for Linux.
- **Play guest audio on this Mac**: sends guest sound to your default output.
- **Send this Mac's microphone to the guest**: needs microphone permission the first time you start the machine.

### 11. Serial console

Serial ports carry text, which is handy for Linux installers and kernel logs.

1. **Hardware ▸ Serial Ports**: keep the default **console** port and set **Output** to **Live console**.
2. Start the machine and open the **Serial** tab.
3. Type in the field at the bottom and press Return. Text is sent to the guest.

Use **Log file** instead to record output to `logs/serial-<id>.log` inside the bundle. The Serial tab shows the log. Use **Disconnected** to drop the port.

```text
Serial · console · Live console
[    0.000000] Linux version 6.12.0 (root@builder) ...
[    1.203841] EFI stub: Booting Linux Kernel...
debian login:
```

### 12. Clipboard, vsock, entropy, balloon, and USB

Open **Hardware ▸ Devices** and turn on what you need:

- **Clipboard sharing (SPICE agent)**: copy and paste between the host and the guest. Install the SPICE agent in Linux (`spice-vdagent`); macOS guests need no extra agent.
- **Socket device (vsock)**: host–guest sockets for agents and file transfer tools.
- **Entropy device (virtio-rng)**: gives the guest a hardware random source. Keep it on.
- **Memory balloon**: lets the host reclaim unused guest memory.
- **USB controller (XHCI)**: needed for USB devices. Installer ISOs on USB storage turn it on automatically.

### 13. Snapshots: save and restore state

The **Snapshots** tab saves the machine's memory and devices, so you can resume from that exact moment.

1. Start the machine and let it reach a state you want to keep.
2. In **Take a Snapshot**, type `Before upgrade` and click **Save State**. The machine pauses, saves, and resumes.
3. Shut the machine down. Click **Restore** on the snapshot and confirm **Restore and Resume**.

```text
Before upgrade     Today, 6:20 PM · 3.1 GB
Clean install      Yesterday, 9:02 AM · 2.4 GB
```

Restoring discards unsaved work since the snapshot. Delete a snapshot to free its space.

### 14. Menu bar and keyboard shortcuts

**Machine** menu, acting on the sidebar selection:

| Item | Shortcut |
| --- | --- |
| New Machine… | ⌘N |
| Start | ⌘R |
| Pause | ⇧⌘P |
| Resume | ⇧⌘P |
| Shut Down | ⌘. |
| Force Stop | ⌥⌘. |
| Save Snapshot… | (none) |
| Show in Finder | (none) |
| Delete Machine… | (none) |

Delete moves the bundle to the Trash, and only after you stop the machine.

### 15. Diagnostics

Open **SiliconVirt ▸ Settings…** to see:

- whether virtualization is supported on this Mac,
- Rosetta status,
- how many bridgeable interfaces exist,
- the host's maximum vCPU count and memory,
- the path to your machines folder.

Use this pane first when a machine won't start.

---

## Where your machines live

Each machine is one folder:

```text
~/Library/Containers/rebel.gloomy.SiliconVirt/Data/Library/Application Support/SiliconVirt/Machines/
└── Debian 13.svvm/
    ├── vm.json                   configuration, editable with any text editor when stopped
    ├── platform/
    │   ├── machine-identifier.bin
    │   ├── hardware-model.bin    macOS guests
    │   ├── auxiliary-storage.bin macOS guests
    │   └── efi-variables.bin     Linux UEFI guests
    ├── disks/
    │   └── disk0.img
    ├── snapshots/
    │   ├── <uuid>.vzstate
    │   └── <uuid>.json
    ├── logs/
    │   └── serial-<uuid>.log
    └── restore/
        └── UniversalMac_*.ipsw
```

Copy the folder to back up a machine. Keep `platform/` with its disk, because it holds the machine's identity. Deleting a machine moves its folder to the Trash.

## Architecture

```text
SiliconVirt (SwiftUI app)
 ├── Views: sidebar, detail tabs, console, hardware editors, wizard
 ├── AppModel: library, sessions, machine creation
 └── depends on ▼
SiliconVirtKit (UI-free library)
 ├── Model       VMConfiguration and friends (Codable, validated)
 ├── Library     VMLibrary, VMBundle, DiskImage, BookmarkResolver
 ├── Builder     VirtualMachineBuilder: model → VZVirtualMachineConfiguration
 ├── Runtime     VirtualMachineSession, RuntimeResources, SnapshotStore, host networking
 └── Install     MachineProvisioner, RestoreImageService, RosettaSupport
        ▼
Virtualization.framework · vmnet · Foundation
```

The model is the source of truth. The UI edits `vm.json`, and the builder turns that into framework objects on every start. A machine's configuration always matches what runs.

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
| `VZDiskImageStorageDeviceAttachment` | disk image | Storage |
| `VZDiskBlockDeviceStorageDeviceAttachment` | block device | Storage |
| `VZNetworkBlockDeviceStorageDeviceAttachment` | network block | Storage |
| `VZNATNetworkDeviceAttachment` | NAT | Network |
| `VZBridgedNetworkDeviceAttachment` | bridged | Network |
| `VZFileHandleNetworkDeviceAttachment` | Unix datagram socket | Network |
| `VZVmnetNetworkDeviceAttachment` | vmnet shared, host-only | Network |
| `VZVirtioNetworkDeviceConfiguration`, `VZMACAddress` | MAC addresses | Network |
| `VZVirtioFileSystemDeviceConfiguration`, `VZSingleDirectoryShare`, `VZMultipleDirectoryShare` | folder shares | Shared Folders |
| `VZLinuxRosettaDirectoryShare` | Rosetta | Shared Folders |
| `VZVirtioGraphicsDeviceConfiguration` | VirtIO GPU | Graphics |
| `VZMacGraphicsDeviceConfiguration` | Mac displays | Graphics |
| `VZMacKeyboardConfiguration`, `VZUSBKeyboardConfiguration` | keyboard | Input and Audio |
| `VZMacTrackpadConfiguration`, `VZUSBScreenCoordinatePointingDeviceConfiguration` | pointer | Input and Audio |
| `VZVirtioSoundDeviceConfiguration` | output and input streams | Input and Audio |
| `VZVirtioConsoleDeviceSerialPortConfiguration` | serial ports | Serial Ports, Serial tab |
| `VZFileSerialPortAttachment`, `VZFileHandleSerialPortAttachment` | log file, live console | Serial |
| `VZVirtioConsoleDeviceConfiguration`, `VZSpiceAgentPortAttachment` | clipboard | Devices |
| `VZVirtioSocketDeviceConfiguration` | vsock | Devices |
| `VZVirtioEntropyDeviceConfiguration` | entropy | Devices |
| `VZVirtioTraditionalMemoryBalloonDeviceConfiguration` | balloon | Devices |
| `VZVirtualMachine` start, pause, resume, stop, requestStop | lifecycle | Toolbar, menu |
| `saveMachineStateTo`, `restoreMachineStateFrom` | snapshots | Snapshots |
| `VZVirtualMachineView` | console | Console |
| `VZVirtualMachineDelegate` | stop events | Status, errors |

**Not in this release:**

- USB passthrough (`VZUSBPassthroughDeviceConfiguration`) needs an accessory object the framework issues to signed apps with extra entitlements.
- Custom VirtIO devices (`VZCustomVirtioDeviceConfiguration`) need code-level providers, so they are for developers writing their own device model.
- macOS 27 guest provisioning options and machine labels are not exposed yet.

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

Bridged and vmnet networks need `com.apple.vm.networking`. Apple grants it on request, so add it to the entitlements file only after you have it.

## Development

```text
Package.swift
Sources/
  SiliconVirtKit/     library: model, builder, runtime, install
  SiliconVirtApp/     SwiftUI app
Tests/
  SiliconVirtKitTests/
Resources/            Info.plist, entitlements
scripts/make-app.sh   builds and signs dist/SiliconVirt.app
```

- Run tests with `swift test`. They cover the model, bundles, disks, snapshots, and the builder's mapping. Framework validation needs the entitlement, so the builder tests skip it.
- Keep `structuralIssues()` in step with any new model rule.
- Add new framework features to `VirtualMachineBuilder`, then add a UI editor and a test.

## Versioning and commits

- [Semantic Versioning](https://semver.org/). Current release: **0.1.0**.
- [Conventional Commits](https://www.conventionalcommits.org/): `feat(kit): …`, `fix(ui): …`, `docs: …`.
- [Keep a Changelog](https://keepachangelog.com/) format in [CHANGELOG.md](CHANGELOG.md).

## Vibe-coded notes

This project was built in one pass with an AI coding assistant, and it shows in places. These notes are honest about what happened and what is still rough:

- **The shape came from the framework headers.** Most type and method names were checked against the macOS 27 SDK, including several renames (`restoreMachineStateFrom(url:)`, `VZMacOSInstaller(virtualMachine:restoringFromImageAt:)`, `isForcedReadOnly:`). The compiler caught each one.
- **Unit tests cover the logic, not the hypervisor.** Booting a real guest needs an entitlement-signed build and an installer, so the end-to-end path (boot a Linux ISO, install macOS, save and restore) is the first thing to test on your own machine.
- **Some UI copy is aspirational.** The Rosetta binfmt snippet and the Linux mount commands are the standard recipes, but check them against your distribution.
- **Snapshots are a thin layer over framework save and restore.** They are fast but tied to the exact configuration, so editing hardware after a snapshot may make it unrestorable. The framework enforces this; SiliconVirt does not yet warn about it.
- **Serial live console output is buffered in memory** and capped at 200 KB per port. Use a log file for long sessions.
- **Machines must be stopped to edit.** This is deliberate: the framework cannot change devices on a running machine.
- **The Swift language mode is 5.** The app targets Swift 6.2 tooling, but the framework's Objective-C completion handlers are not fully `Sendable`-annotated, so strict concurrency would produce noise without benefit yet.

If you find a rough edge, open an issue. Honest bug reports are the best part of a vibe-coded project.

## License

SiliconVirt is released under the [MIT License](LICENSE).

Copyright © 2026 Gloomy Rebel.
