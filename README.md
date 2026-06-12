# JoyKeys — Joy-Con Keyboard Mapper for macOS

Remap Nintendo Joy-Con buttons to keyboard shortcuts, mouse clicks, and scroll
actions on macOS. Lightweight, no bloat — write your own mappings and get out
of the way.

<img src="Resources/logo.png" width="128" alt="JoyKeys icon">

## Features

- **All Joy-Con buttons** — face buttons (A/B/X/Y, sideways D-pad), SL/SR,
  L/ZL, R/ZR, stick click, Capture, Home, +/−
- **4 action types** — keystroke (with modifiers), mouse click, scroll wheel, zoom
- **Record system shortcuts** — including ⌘⇧3 (screenshot) and other
  system-level hotkeys via CGEventTap
- **Import / Export** — share mappings as JSON
- **Auto-detect** — shows only the button group for the Joy-Con you have
  connected (left, right, or both)
- **Menu bar icon** — stays out of the way when you don't need the window
- **~1,200 lines of Swift** — readable, auditable, no frameworks beyond
  system libraries

## Requirements

- macOS 13+ (Ventura or later)
- Nintendo Joy-Con (L) or (R), paired via Bluetooth
- Accessibility permission (to synthesize keyboard events)
- Input Monitoring permission (to record system-level shortcuts)

## Quick Start

```bash
git clone https://github.com/xxx1766/JoyKeys.git
cd JoyKeys
make run
```

On first launch, grant the permissions macOS asks for (System Settings →
Privacy & Security → Accessibility / Input Monitoring / Bluetooth), then
quit and relaunch.

## Build from Source

```bash
make build      # builds JoyKeys.app
make dmg        # builds JoyKeys.dmg (installer)
make run        # builds and launches
make clean      # removes build artifacts
```

No Xcode required — uses Swift Package Manager + Makefile.

## Usage

1. Pair your Joy-Con via System Settings → Bluetooth
2. Launch JoyKeys
3. In the window, click a button row → choose an action from the menu:
   - **Record keystroke…** — press any keyboard shortcut to capture it
   - **Mouse click** — left / right / middle
   - **Scroll page** — up / down / left / right (×3 or ×8 speed)
   - **Zoom (⌘+scroll)** — zoom in / out
4. Press the corresponding Joy-Con button — your action fires

Config is saved to `~/Library/Application Support/JoyKeys/mappings.json`.

## Known Limitations

- **Stick (analog) is not supported.** macOS's `AppleGameControllerPersonality`
  driver intercepts Joy-Con stick data, and reading it requires a signed app
  with additional entitlements. All digital buttons work fine.
- Standard gamepads (Xbox, PlayStation) are detected via GameController.framework
  but have not been tested end-to-end in this release.
- Ad-hoc signed — Gatekeeper will warn on first launch. Right-click → Open
  → Open Anyway.

## Project Structure

```
Sources/JoyKeys/
├── main.swift                 # NSApp entry point
├── AppDelegate.swift          # Window, menu bar, permissions
├── ControllerManager.swift    # Glues GameController + HID into one event stream
├── HIDController.swift        # IOKit HID — reads Joy-Con reports directly
├── ControllerButton.swift     # Button registry (Standard, Joy-Con L, Joy-Con R)
├── KeyEmitter.swift           # CGEvent keyboard / mouse / scroll synthesis
├── MappingStore.swift         # JSON persistence + import/export
└── ContentView.swift          # SwiftUI UI + key recorder
```

## References & Acknowledgments

This project was inspired by **[ControllerKeys](https://github.com/NSEvent/xbox-controller-mapper)**
by Kevin Tang, the definitive macOS controller remapper. If you need full
features (stick-as-mouse, gyroscope, touchpad, per-app profiles, scripting,
proper code signing), that's the app to get.

JoyKeys exists because I wanted a minimal, auditable, open-source tool for
the one thing I actually do: map Joy-Con buttons to keyboard shortcuts.
ControllerKeys is the right answer for everything else.

Thanks to the Nintendo Switch reverse-engineering community for their
documentation of the Joy-Con HID protocol.