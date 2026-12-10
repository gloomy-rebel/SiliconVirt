# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

## [0.3.0] - 2026-12-09

### Added
- New machines get one NAT network device by default, so they have an Internet connection out of the box.

### Fixed
- New machines were created without any network device and could not reach the Internet.

## [0.2.0] - 2026-12-09

### Added
- App icon: a chip over stacked virtual machine layers, delivered as SVG and bundled as `AppIcon.icns`.
- Machine context menu in the sidebar: Start, Shut Down, Force Stop, Rename, Duplicate, and Delete.
- Duplicate creates a copy with its own disks and a new machine identifier; snapshots are not copied.
- Rename changes the displayed name and the bundle folder (only while the machine is stopped).

## [0.1.0] - 2026-12-09

### Added
- SwiftUI app for creating, running, and editing Linux and macOS virtual machines on Apple silicon.
- `SiliconVirtKit` library: configuration model, bundle store, builder, runtime session, snapshots, and installer helpers.
- Linux guests: UEFI boot with an installer ISO, direct Linux kernel boot, and persistent EFI variables.
- macOS guests: download the latest supported restore image or use a local IPSW, then install with progress.
- Storage: VirtIO block, NVMe, and USB mass storage; new, existing, ISO, block-device, and network-block disks; caching and sync modes.
- Networking: NAT, bridged, Unix datagram sockets, and vmnet shared and host-only networks; MAC address editing.
- Shared folders: VirtIO-FS single and multiple folder shares, and Rosetta for Linux.
- Graphics: VirtIO GPU scanouts and Mac displays; keyboard and pointing device selection.
- Audio output and microphone input.
- Serial ports with a live console or log file, vsock, entropy, memory balloon, USB controller, and SPICE clipboard sharing.
- Save and restore machine state, with a snapshot list.
- Console with system-key capture and automatic display reconfiguration.
- Menu bar commands for every lifecycle action.
- Settings window with host capability diagnostics.
- MIT license.
