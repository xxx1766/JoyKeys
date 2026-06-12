import Foundation
import CoreGraphics

/// What a controller button does when pressed.
enum Action: Codable, Equatable {
    case keystroke(keyCode: UInt16, modifiers: UInt64)
    case mouseClick(button: MouseButton)
    case scroll(direction: ScrollDirection, amount: Int32)
    case zoom(ZoomDirection)   // ⌘ + scroll, system-wide zoom-by-modifier shortcut

    enum MouseButton: String, Codable { case left, right, middle }
    enum ScrollDirection: String, Codable { case up, down, left, right }
    enum ZoomDirection: String, Codable { case `in`, out }

    var displayString: String {
        switch self {
        case .keystroke(let kc, let mods):
            return KeyDescriber.describe(keyCode: kc, modifiers: CGEventFlags(rawValue: mods))
        case .mouseClick(.left):    return "🖱 Left click"
        case .mouseClick(.right):   return "🖱 Right click"
        case .mouseClick(.middle):  return "🖱 Middle click"
        // Wheel direction is inverted from page direction (natural scrolling).
        case .scroll(.down,  let a): return "↑ Page up (×\(a))"
        case .scroll(.up,    let a): return "↓ Page down (×\(a))"
        case .scroll(.right, let a): return "← Page left (×\(a))"
        case .scroll(.left,  let a): return "→ Page right (×\(a))"
        case .zoom(.in):            return "🔍 Zoom in (⌘+scroll)"
        case .zoom(.out):           return "🔍 Zoom out (⌘+scroll)"
        }
    }
}

final class KeyEmitter {
    private let src = CGEventSource(stateID: .hidSystemState)

    func emit(_ action: Action) {
        switch action {
        case .keystroke(let kc, let mods):  emitKey(code: CGKeyCode(kc), flags: CGEventFlags(rawValue: mods))
        case .mouseClick(let btn):          emitClick(button: btn)
        case .scroll(let dir, let amount):  emitScroll(direction: dir, amount: amount, withCommand: false)
        case .zoom(let dir):
            let amount: Int32 = (dir == .in) ? 3 : -3
            emitScroll(direction: .up, amount: amount, withCommand: true)
        }
    }

    private func emitKey(code: CGKeyCode, flags: CGEventFlags) {
        let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)
        let up   = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func emitClick(button: Action.MouseButton) {
        let loc = CGEvent(source: nil)?.location ?? .zero
        let (downType, upType, cgBtn): (CGEventType, CGEventType, CGMouseButton)
        switch button {
        case .left:   (downType, upType, cgBtn) = (.leftMouseDown,   .leftMouseUp,   .left)
        case .right:  (downType, upType, cgBtn) = (.rightMouseDown,  .rightMouseUp,  .right)
        case .middle: (downType, upType, cgBtn) = (.otherMouseDown,  .otherMouseUp,  .center)
        }
        CGEvent(mouseEventSource: src, mouseType: downType,
                mouseCursorPosition: loc, mouseButton: cgBtn)?.post(tap: .cghidEventTap)
        CGEvent(mouseEventSource: src, mouseType: upType,
                mouseCursorPosition: loc, mouseButton: cgBtn)?.post(tap: .cghidEventTap)
    }

    private func emitScroll(direction: Action.ScrollDirection, amount: Int32, withCommand: Bool) {
        // Modern macOS apps (browsers, Finder, Preview) often ignore .line-unit
        // synthetic scroll. Emit .pixel units with a meaningful step size, and
        // post both a line and pixel event for legacy apps.
        let pixelStep: Int32 = 18 * amount   // ~one notch ≈ 18 px × multiplier
        let v: Int32
        let h: Int32
        switch direction {
        case .up:    v =  pixelStep; h = 0
        case .down:  v = -pixelStep; h = 0
        case .left:  v = 0;          h =  pixelStep
        case .right: v = 0;          h = -pixelStep
        }

        // Pixel-unit event (preferred by modern apps).
        let pixelEvt: CGEvent? = (h == 0)
            ? CGEvent(scrollWheelEvent2Source: src, units: .pixel,
                      wheelCount: 1, wheel1: v, wheel2: 0, wheel3: 0)
            : CGEvent(scrollWheelEvent2Source: src, units: .pixel,
                      wheelCount: 2, wheel1: 0, wheel2: h, wheel3: 0)
        if withCommand { pixelEvt?.flags = .maskCommand }
        pixelEvt?.post(tap: .cghidEventTap)

        // Line-unit event (legacy apps, also some menus/scrollbars).
        let lineV: Int32 = v == 0 ? 0 : (v > 0 ? amount : -amount)
        let lineH: Int32 = h == 0 ? 0 : (h > 0 ? amount : -amount)
        let lineEvt: CGEvent? = (lineH == 0)
            ? CGEvent(scrollWheelEvent2Source: src, units: .line,
                      wheelCount: 1, wheel1: lineV, wheel2: 0, wheel3: 0)
            : CGEvent(scrollWheelEvent2Source: src, units: .line,
                      wheelCount: 2, wheel1: 0, wheel2: lineH, wheel3: 0)
        if withCommand { lineEvt?.flags = .maskCommand }
        lineEvt?.post(tap: .cghidEventTap)
    }
}

// MARK: - Key name formatting (used by UI + Action.displayString)

enum KeyDescriber {
    static func describe(keyCode: UInt16, modifiers: CGEventFlags) -> String {
        var s = ""
        if modifiers.contains(.maskControl)   { s += "⌃" }
        if modifiers.contains(.maskAlternate) { s += "⌥" }
        if modifiers.contains(.maskShift)     { s += "⇧" }
        if modifiers.contains(.maskCommand)   { s += "⌘" }
        s += keyName(keyCode)
        return s
    }

    static func keyName(_ k: UInt16) -> String {
        let map: [UInt16: String] = [
            0x24: "↩", 0x4C: "⌤", 0x30: "⇥", 0x31: "Space",
            0x33: "⌫", 0x75: "⌦", 0x35: "⎋",
            0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
            0x73: "Home", 0x77: "End", 0x74: "PgUp", 0x79: "PgDn",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4",
            0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
            0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        ]
        if let m = map[k] { return m }
        return "key\(k)"
    }
}
