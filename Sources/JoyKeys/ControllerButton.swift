import Foundation

/// A logical button on whichever controller is connected.
/// `id` is stable across sessions (used as persistence key).
struct ControllerButton: Identifiable, Hashable, Codable {
    let id: String
    let displayName: String
    let group: String   // e.g. "Standard", "Joy-Con (L)", "Joy-Con (R)"

    static func == (a: ControllerButton, b: ControllerButton) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Standard MFi / Xbox / PS layout via GameController.framework.
enum StandardButtons {
    static let all: [ControllerButton] = [
        .init(id: "std.a",          displayName: "A / ✕",            group: "Standard"),
        .init(id: "std.b",          displayName: "B / ◯",            group: "Standard"),
        .init(id: "std.x",          displayName: "X / ◻",            group: "Standard"),
        .init(id: "std.y",          displayName: "Y / △",            group: "Standard"),
        .init(id: "std.dpadUp",     displayName: "D-Pad ↑",          group: "Standard"),
        .init(id: "std.dpadDown",   displayName: "D-Pad ↓",          group: "Standard"),
        .init(id: "std.dpadLeft",   displayName: "D-Pad ←",          group: "Standard"),
        .init(id: "std.dpadRight",  displayName: "D-Pad →",          group: "Standard"),
        .init(id: "std.l1",         displayName: "L1 / LB",          group: "Standard"),
        .init(id: "std.r1",         displayName: "R1 / RB",          group: "Standard"),
        .init(id: "std.l2",         displayName: "L2 / LT",          group: "Standard"),
        .init(id: "std.r2",         displayName: "R2 / RT",          group: "Standard"),
        .init(id: "std.l3",         displayName: "L3 (stick click)", group: "Standard"),
        .init(id: "std.r3",         displayName: "R3 (stick click)", group: "Standard"),
        .init(id: "std.menu",       displayName: "Menu / +",         group: "Standard"),
        .init(id: "std.options",    displayName: "Options / −",      group: "Standard"),
        .init(id: "std.home",       displayName: "Home / PS / Xbox", group: "Standard"),
    ]
    static let byId: [String: ControllerButton] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

/// Joy-Con (L) in simple-HID mode (sideways layout when used alone).
/// Button names use the physical labels — bit positions follow Nintendo's
/// simple HID report (ReportID 0x3F) reverse-engineering reference.
enum JoyConLButtons {
    static let all: [ControllerButton] = [
        // Sideways layout — when the left Joy-Con is used standalone
        // (held horizontally with SL/SR on top), these are its face buttons.
        // Mapping: physical ↓=A (bottom), →=X (right), ←=B (left), ↑=Y (top)
        .init(id: "jcL.down",     displayName: "L: A  (sideways ↓)", group: "Joy-Con (L)"),
        .init(id: "jcL.right",    displayName: "L: X  (sideways →)", group: "Joy-Con (L)"),
        .init(id: "jcL.left",     displayName: "L: B  (sideways ←)", group: "Joy-Con (L)"),
        .init(id: "jcL.up",       displayName: "L: Y  (sideways ↑)", group: "Joy-Con (L)"),
        .init(id: "jcL.sl",       displayName: "L: SL",              group: "Joy-Con (L)"),
        .init(id: "jcL.sr",       displayName: "L: SR",              group: "Joy-Con (L)"),
        .init(id: "jcL.minus",    displayName: "L: −",               group: "Joy-Con (L)"),
        .init(id: "jcL.stick",    displayName: "L: Stick click",     group: "Joy-Con (L)"),
        .init(id: "jcL.capture",  displayName: "L: Capture (◻)",     group: "Joy-Con (L)"),
        .init(id: "jcL.l",        displayName: "L: L shoulder",      group: "Joy-Con (L)"),
        .init(id: "jcL.zl",       displayName: "L: ZL trigger",      group: "Joy-Con (L)"),
    ]
    /// bitIndex in the 16-bit button field of report 0x3F → button id
    static let byBit: [Int: ControllerButton] = [
        0:  all[0],   // Down
        1:  all[1],   // Right
        2:  all[2],   // Left
        3:  all[3],   // Up
        4:  all[4],   // SL
        5:  all[5],   // SR
        8:  all[6],   // Minus
        10: all[7],   // L stick click
        13: all[8],   // Capture
        14: all[9],   // L
        15: all[10],  // ZL
    ]
}

/// Joy-Con (R) in simple-HID mode.
enum JoyConRButtons {
    static let all: [ControllerButton] = [
        .init(id: "jcR.a",        displayName: "R: A",               group: "Joy-Con (R)"),
        .init(id: "jcR.x",        displayName: "R: X",               group: "Joy-Con (R)"),
        .init(id: "jcR.b",        displayName: "R: B",               group: "Joy-Con (R)"),
        .init(id: "jcR.y",        displayName: "R: Y",               group: "Joy-Con (R)"),
        .init(id: "jcR.sl",       displayName: "R: SL",              group: "Joy-Con (R)"),
        .init(id: "jcR.sr",       displayName: "R: SR",              group: "Joy-Con (R)"),
        .init(id: "jcR.plus",     displayName: "R: +",               group: "Joy-Con (R)"),
        .init(id: "jcR.stick",    displayName: "R: Stick click",     group: "Joy-Con (R)"),
        .init(id: "jcR.home",     displayName: "R: Home",            group: "Joy-Con (R)"),
        .init(id: "jcR.r",        displayName: "R: R shoulder",      group: "Joy-Con (R)"),
        .init(id: "jcR.zr",       displayName: "R: ZR trigger",      group: "Joy-Con (R)"),
    ]
    static let byBit: [Int: ControllerButton] = [
        0:  all[0],   // A
        1:  all[1],   // X
        2:  all[2],   // B
        3:  all[3],   // Y
        4:  all[4],   // SL
        5:  all[5],   // SR
        9:  all[6],   // Plus
        11: all[7],   // R stick click
        12: all[8],   // Home
        14: all[9],   // R
        15: all[10],  // ZR
    ]
}

/// Master registry of every button the app knows about.
enum ButtonRegistry {
    static let groups: [(name: String, buttons: [ControllerButton])] = [
        ("Standard",      StandardButtons.all),
        ("Joy-Con (L)",   JoyConLButtons.all),
        ("Joy-Con (R)",   JoyConRButtons.all),
    ]
    static let all: [ControllerButton] = groups.flatMap { $0.buttons }
    static let byId: [String: ControllerButton] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}
