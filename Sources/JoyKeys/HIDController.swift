import Foundation
import IOKit
import IOKit.hid

/// Reads Joy-Con button input directly from IOKit HID, since
/// GameController.framework on macOS does not enumerate Joy-Cons.
///
/// Stick data is intentionally not handled: on macOS the
/// AppleGameControllerPersonality driver intercepts the Joy-Con and zeros out
/// the analog axes in both the raw input reports (0x3F simple-HID and 0x30
/// standard) and the element-level callbacks. Reading sticks requires a
/// signed app with proper entitlements (and possibly a private API path).
/// All face buttons / D-pad / triggers / shoulder / capture / home / stick-click
/// remain fully usable.
final class HIDController {
    typealias Callback = (ControllerButton, Bool) -> Void

    private let nintendoVendorID: Int = 0x057E
    private let pidJoyConLeft:   Int = 0x2006
    private let pidJoyConRight:  Int = 0x2007

    private var manager: IOHIDManager?
    private var sessions: [ObjectIdentifier: DeviceSession] = [:]
    /// Joy-Cons can match through more than one HID endpoint at once (raw HID
    /// + Apple's driver wrapper). Track which serial numbers are already in
    /// use so we ignore the duplicate.
    private var seenSerials: Set<String> = []
    private let onEvent: Callback
    private let onConnectionChange: ([String]) -> Void

    /// Heap-allocated per-device state. Its address is the input-report
    /// callback's context so we know which device each report came from.
    private final class DeviceSession {
        let device: IOHIDDevice
        let product: String
        let isLeft: Bool
        let buffer: UnsafeMutablePointer<UInt8>
        let bufferLen: Int
        var lastButtons: UInt16 = 0
        var lastStandardButtons: UInt32 = 0
        weak var owner: HIDController?

        init(device: IOHIDDevice, product: String, isLeft: Bool, owner: HIDController) {
            self.device = device
            self.product = product
            self.isLeft = isLeft
            self.bufferLen = 64
            self.buffer = .allocate(capacity: bufferLen)
            self.buffer.initialize(repeating: 0, count: bufferLen)
            self.owner = owner
        }
        deinit { buffer.deallocate() }
    }

    init(onEvent: @escaping Callback,
         onConnectionChange: @escaping ([String]) -> Void) {
        self.onEvent = onEvent
        self.onConnectionChange = onConnectionChange
    }

    func start() {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = m

        let matches: [[String: Any]] = [
            [kIOHIDVendorIDKey  as String: nintendoVendorID,
             kIOHIDProductIDKey as String: pidJoyConLeft],
            [kIOHIDVendorIDKey  as String: nintendoVendorID,
             kIOHIDProductIDKey as String: pidJoyConRight],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(m, matches as CFArray)

        let ctx = Unmanaged.passUnretained(self).toOpaque()

        IOHIDManagerRegisterDeviceMatchingCallback(m, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<HIDController>.fromOpaque(ctx).takeUnretainedValue().opened(device)
        }, ctx)

        IOHIDManagerRegisterDeviceRemovalCallback(m, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<HIDController>.fromOpaque(ctx).takeUnretainedValue().removed(device)
        }, ctx)

        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(),
                                         CFRunLoopMode.defaultMode.rawValue)
        let r = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        if r != kIOReturnSuccess {
            NSLog("[JoyKeys] IOHIDManagerOpen failed: 0x\(String(r, radix: 16))")
        }
    }

    private func opened(_ device: IOHIDDevice) {
        let pid = (IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int) ?? 0
        let product = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String)
                       ?? "Joy-Con"
        let serial = (IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String) ?? ""

        // Dedup duplicate HID endpoints for the same physical Joy-Con.
        if !serial.isEmpty {
            if seenSerials.contains(serial) { return }
            seenSerials.insert(serial)
        }

        let isLeft = (pid == pidJoyConLeft)
        let session = DeviceSession(device: device, product: product, isLeft: isLeft, owner: self)
        sessions[ObjectIdentifier(device)] = session

        let ctx = Unmanaged.passUnretained(session).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, session.buffer, session.bufferLen,
            { ctx, _, _, _, reportID, report, length in
                guard let ctx else { return }
                let sess = Unmanaged<DeviceSession>.fromOpaque(ctx).takeUnretainedValue()
                sess.owner?.handleReport(session: sess,
                                          reportID: reportID,
                                          bytes: UnsafeBufferPointer(start: report, count: length))
            }, ctx)

        notifyConnections()
    }

    private func removed(_ device: IOHIDDevice) {
        if let session = sessions.removeValue(forKey: ObjectIdentifier(device)),
           let serial = IOHIDDeviceGetProperty(session.device, kIOHIDSerialNumberKey as CFString) as? String {
            seenSerials.remove(serial)
        }
        notifyConnections()
    }

    private func notifyConnections() {
        let names = sessions.values.map { $0.product }.sorted()
        DispatchQueue.main.async { self.onConnectionChange(names) }
    }

    private func handleReport(session: DeviceSession,
                              reportID: UInt32,
                              bytes: UnsafeBufferPointer<UInt8>) {
        switch reportID {
        case 0x3F:
            // Simple HID (Joy-Con default — 12 bytes):
            //   [0]    report id
            //   [1..2] 16-bit button bitfield
            //   [3..]  hat + analog (driver-stripped on macOS, ignored)
            guard bytes.count >= 3 else { return }
            let buttons = UInt16(bytes[1]) | (UInt16(bytes[2]) << 8)
            dispatchSimple(session: session, buttons: buttons)

        case 0x30, 0x21, 0x31:
            // Standard input report (sent when driver/firmware decides to):
            //   [0]    report id
            //   [1]    timer
            //   [2]    battery + connection info
            //   [3]    right-side buttons   (Y X B A SR SL R ZR)
            //   [4]    shared buttons       (− + Rstick Lstick Home Capture _ ChargingGrip)
            //   [5]    left-side buttons    (↓ ↑ → ← SR SL L ZL)
            //   [6..11] stick data (driver-stripped on macOS, ignored)
            guard bytes.count >= 6 else { return }
            dispatchStandard(session: session,
                             right: bytes[3], shared: bytes[4], left: bytes[5])

        default:
            return
        }
    }

    private func dispatchSimple(session: DeviceSession, buttons: UInt16) {
        let prev = session.lastButtons
        session.lastButtons = buttons
        let changed = prev ^ buttons
        if changed == 0 { return }
        let table = session.isLeft ? JoyConLButtons.byBit : JoyConRButtons.byBit
        for (bit, btn) in table {
            let mask: UInt16 = 1 << bit
            if (changed & mask) != 0 {
                onEvent(btn, (buttons & mask) != 0)
            }
        }
    }

    private func dispatchStandard(session: DeviceSession,
                                  right: UInt8, shared: UInt8, left: UInt8) {
        let packed: UInt32 = (UInt32(right) << 16) | (UInt32(shared) << 8) | UInt32(left)
        let prev = session.lastStandardButtons
        session.lastStandardButtons = packed
        let changed = packed ^ prev
        if changed == 0 { return }

        if session.isLeft {
            let leftChanged   = UInt8(changed & 0xFF)
            let sharedChanged = UInt8((changed >> 8) & 0xFF)
            emit(byte: left,   changed: leftChanged,   map: Self.stdLeftSideMap_L)
            emit(byte: shared, changed: sharedChanged, map: Self.stdSharedMap_L)
        } else {
            let rightChanged  = UInt8((changed >> 16) & 0xFF)
            let sharedChanged = UInt8((changed >> 8)  & 0xFF)
            emit(byte: right,  changed: rightChanged,  map: Self.stdRightSideMap_R)
            emit(byte: shared, changed: sharedChanged, map: Self.stdSharedMap_R)
        }
    }

    private func emit(byte: UInt8, changed: UInt8, map: [Int: ControllerButton]) {
        if changed == 0 { return }
        for (bit, btn) in map {
            let mask: UInt8 = 1 << bit
            if (changed & mask) != 0 {
                onEvent(btn, (byte & mask) != 0)
            }
        }
    }

    // MARK: - Standard report bit-position tables

    // JoyConLButtons.all: 0:Down 1:Right 2:Left 3:Up 4:SL 5:SR 6:Minus 7:Stick 8:Capture 9:L 10:ZL
    private static let stdLeftSideMap_L: [Int: ControllerButton] = [
        0: JoyConLButtons.all[0],    // Down
        1: JoyConLButtons.all[3],    // Up
        2: JoyConLButtons.all[1],    // Right
        3: JoyConLButtons.all[2],    // Left
        4: JoyConLButtons.all[5],    // SR
        5: JoyConLButtons.all[4],    // SL
        6: JoyConLButtons.all[9],    // L
        7: JoyConLButtons.all[10],   // ZL
    ]
    private static let stdSharedMap_L: [Int: ControllerButton] = [
        0: JoyConLButtons.all[6],    // Minus
        3: JoyConLButtons.all[7],    // Stick click
        5: JoyConLButtons.all[8],    // Capture
    ]
    // JoyConRButtons.all: 0:A 1:X 2:B 3:Y 4:SL 5:SR 6:Plus 7:Stick 8:Home 9:R 10:ZR
    private static let stdRightSideMap_R: [Int: ControllerButton] = [
        0: JoyConRButtons.all[3],    // Y
        1: JoyConRButtons.all[1],    // X
        2: JoyConRButtons.all[2],    // B
        3: JoyConRButtons.all[0],    // A
        4: JoyConRButtons.all[4],    // SR
        5: JoyConRButtons.all[5],    // SL
        6: JoyConRButtons.all[9],    // R
        7: JoyConRButtons.all[10],   // ZR
    ]
    private static let stdSharedMap_R: [Int: ControllerButton] = [
        1: JoyConRButtons.all[6],    // Plus
        2: JoyConRButtons.all[7],    // Stick click
        4: JoyConRButtons.all[8],    // Home
    ]
}
