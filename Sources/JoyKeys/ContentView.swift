import SwiftUI
import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var store: MappingStore
    @ObservedObject var manager: ControllerManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Controller").font(.caption).foregroundColor(.secondary)
                    Text(manager.connected).font(.headline)
                }
                Spacer()
                Toggle("Enabled", isOn: $store.enabled)
                    .toggleStyle(.switch)
            }

            if let last = manager.lastPressed {
                Text("Last pressed: \(last.displayName)")
                    .font(.caption).foregroundColor(.secondary)
            } else {
                Text("Press a controller button to identify it.")
                    .font(.caption).foregroundColor(.secondary)
            }

            Divider()

            if visibleGroups.isEmpty {
                VStack(spacing: 6) {
                    Spacer(minLength: 40)
                    Text("Waiting for a controller…")
                        .foregroundColor(.secondary)
                    Text("Connect a Joy-Con or pad via Bluetooth.")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4, pinnedViews: [.sectionHeaders]) {
                        ForEach(visibleGroups, id: \.name) { group in
                            Section(header: groupHeader(group.name)) {
                                ForEach(group.buttons) { btn in
                                    MappingRow(button: btn, store: store)
                                }
                            }
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button("Import…") { importMappings() }
                Menu("Export") {
                    Button("Export to file…") { exportMappings() }
                    Button("Reveal config in Finder") { revealConfig() }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                Text("Config: ~/Library/Application Support/JoyKeys/mappings.json")
                    .font(.caption2).foregroundColor(.secondary)
            }
        }
        .padding(14)
        .frame(minWidth: 500, minHeight: 580)
    }

    // MARK: - Import / export panels

    private func exportMappings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "joykeys-mappings.json"
        panel.title = "Export JoyKeys mappings"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try store.exportData()
            try data.write(to: url)
        } catch {
            presentError("Failed to export: \(error.localizedDescription)")
        }
    }

    private func importMappings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Import JoyKeys mappings"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url) else {
            presentError("Could not read file."); return
        }

        let alert = NSAlert()
        alert.messageText = "Import mappings"
        alert.informativeText = "Replace all existing mappings, or merge into them?"
        alert.addButton(withTitle: "Merge")
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        let choice = alert.runModal()
        guard choice != .alertThirdButtonReturn else { return }
        let merge = (choice == .alertFirstButtonReturn)

        switch store.importData(data, merge: merge) {
        case .ok(let n):
            let info = NSAlert()
            info.messageText = merge ? "Merged \(n) mappings." : "Loaded \(n) mappings."
            info.runModal()
        case .failed(let msg):
            presentError("Import failed: \(msg)")
        }
    }

    private func revealConfig() {
        NSWorkspace.shared.activateFileViewerSelecting([store.configFileURL])
    }

    private func presentError(_ msg: String) {
        let alert = NSAlert()
        alert.messageText = "JoyKeys"
        alert.informativeText = msg
        alert.alertStyle = .warning
        alert.runModal()
    }

    private var visibleGroups: [(name: String, buttons: [ControllerButton])] {
        ButtonRegistry.groups.filter { group in
            switch group.name {
            case "Standard":    return manager.hasStandard
            case "Joy-Con (L)": return manager.hasJoyConLeft
            case "Joy-Con (R)": return manager.hasJoyConRight
            default:            return true
            }
        }
    }

    private func groupHeader(_ name: String) -> some View {
        HStack {
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            Spacer()
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 2)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

struct MappingRow: View {
    let button: ControllerButton
    @ObservedObject var store: MappingStore
    @State private var recording = false

    var body: some View {
        HStack(spacing: 8) {
            Text(button.displayName)
                .frame(width: 170, alignment: .leading)
                .font(.system(.body, design: .rounded))

            if recording {
                KeyRecorderView { mapping in
                    if let m = mapping { store.set(button, m) }
                    recording = false
                    store.recordingFor = nil
                }
                .frame(height: 24)
                .frame(maxWidth: .infinity)
            } else {
                actionMenu
            }

            Button {
                store.set(button, nil)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .opacity(store.mappings[button.id] == nil ? 0.25 : 1)
            .disabled(store.mappings[button.id] == nil)
        }
        .padding(.vertical, 2)
    }

    private var actionMenu: some View {
        Menu {
            Button("Record keystroke…") {
                recording = true
                store.recordingFor = button
            }
            Divider()
            Menu("Mouse click") {
                Button("Left click")   { store.set(button, .mouseClick(button: .left)) }
                Button("Right click")  { store.set(button, .mouseClick(button: .right)) }
                Button("Middle click") { store.set(button, .mouseClick(button: .middle)) }
            }
            Menu("Scroll page") {
                // Labels follow page-content direction (natural scrolling).
                // "Page up" = see content above = wheel scrolls *down*.
                Button("Page up (×3)")    { store.set(button, .scroll(direction: .down,  amount: 3)) }
                Button("Page down (×3)")  { store.set(button, .scroll(direction: .up,    amount: 3)) }
                Button("Page left (×3)")  { store.set(button, .scroll(direction: .right, amount: 3)) }
                Button("Page right (×3)") { store.set(button, .scroll(direction: .left,  amount: 3)) }
                Divider()
                Button("Page up fast (×8)")   { store.set(button, .scroll(direction: .down, amount: 8)) }
                Button("Page down fast (×8)") { store.set(button, .scroll(direction: .up,   amount: 8)) }
            }
            Menu("Zoom (⌘+scroll)") {
                Button("Zoom in")  { store.set(button, .zoom(.in)) }
                Button("Zoom out") { store.set(button, .zoom(.out)) }
            }
        } label: {
            Text(store.mappings[button.id]?.displayString ?? "Click to choose action…")
                .foregroundColor(store.mappings[button.id] == nil ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .menuStyle(.borderlessButton)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color.secondary.opacity(0.4), lineWidth: 0.5)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.gray.opacity(0.08)))
        )
    }
}

// MARK: - Key recorder (captures one keystroke incl. modifiers)

struct KeyRecorderView: NSViewRepresentable {
    let onCapture: (Action?) -> Void

    func makeNSView(context: Context) -> RecorderNSView {
        let v = RecorderNSView()
        v.onCapture = onCapture
        DispatchQueue.main.async { v.window?.makeFirstResponder(v) }
        return v
    }

    func updateNSView(_ nsView: RecorderNSView, context: Context) {
        DispatchQueue.main.async { nsView.window?.makeFirstResponder(nsView) }
    }
}

final class RecorderNSView: NSView {
    var onCapture: ((Action?) -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            installEventTap()
        } else {
            removeEventTap()
        }
    }

    deinit { removeEventTap() }

    private func installEventTap() {
        guard eventTap == nil else { return }
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let v = Unmanaged<RecorderNSView>.fromOpaque(refcon).takeUnretainedValue()
            if type == .keyDown {
                let kc = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                let flags = event.flags

                // Esc cancels.
                if kc == 0x35 {
                    DispatchQueue.main.async { v.onCapture?(nil) }
                    return nil
                }

                let masked = flags.intersection([
                    .maskCommand, .maskShift, .maskAlternate, .maskControl
                ])
                DispatchQueue.main.async {
                    v.onCapture?(.keystroke(keyCode: kc, modifiers: masked.rawValue))
                }
                return nil  // swallow — don't fire ⇧⌘3 etc.
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: ctx
        ) else {
            NSLog("[JoyKeys] CGEvent.tapCreate failed — need Input Monitoring permission")
            return
        }
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = src
    }

    private func removeEventTap() {
        if let src = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        runLoopSource = nil
        eventTap = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                                xRadius: 4, yRadius: 4)
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
        path.fill()
        NSColor.controlAccentColor.setStroke()
        path.stroke()
        let s = "Press a shortcut… (Esc to cancel)"
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.secondaryLabelColor,
            .font: NSFont.systemFont(ofSize: 12)
        ]
        (s as NSString).draw(at: NSPoint(x: 8, y: 4), withAttributes: attrs)
    }

    override func keyDown(with event: NSEvent) {
        // Esc cancels
        if event.keyCode == 0x35 {
            onCapture?(nil); return
        }
        let kc = UInt16(event.keyCode)
        let nsFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cgFlags = Self.cgFlags(from: nsFlags)
        onCapture?(.keystroke(keyCode: kc, modifiers: cgFlags.rawValue))
    }

    private static func cgFlags(from ns: NSEvent.ModifierFlags) -> CGEventFlags {
        var f: CGEventFlags = []
        if ns.contains(.command)  { f.insert(.maskCommand) }
        if ns.contains(.shift)    { f.insert(.maskShift) }
        if ns.contains(.option)   { f.insert(.maskAlternate) }
        if ns.contains(.control)  { f.insert(.maskControl) }
        return f
    }

    private static func describe(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option)  { s += "⌥" }
        if modifiers.contains(.shift)   { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        s += keyName(keyCode)
        return s
    }

    private static func keyName(_ k: UInt16) -> String {
        if let special = specialKey(k) { return special }
        if let s = unicodeName(for: k) { return s.uppercased() }
        return "key\(k)"
    }

    private static func specialKey(_ k: UInt16) -> String? {
        let map: [UInt16: String] = [
            0x24: "↩", 0x4C: "⌤", 0x30: "⇥", 0x31: "Space",
            0x33: "⌫", 0x75: "⌦", 0x35: "⎋",
            0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
            0x73: "Home", 0x77: "End", 0x74: "PgUp", 0x79: "PgDn",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4",
            0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
            0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        ]
        return map[k]
    }

    private static func unicodeName(for keyCode: UInt16) -> String? {
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layoutData = unsafeBitCast(ptr, to: CFData.self) as Data
        var deadKey: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var len = 0
        let status = layoutData.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> OSStatus in
            let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            return UCKeyTranslate(layout, keyCode,
                                  UInt16(kUCKeyActionDisplay), 0,
                                  UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                  &deadKey, chars.count, &len, &chars)
        }
        guard status == noErr, len > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: len)
    }
}
